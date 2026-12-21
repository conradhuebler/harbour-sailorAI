#!/usr/bin/env python3
# Copyright (C) 2026 Conrad Hübler <Conrad.Huebler@gmx.net>
# Claude Generated: scope-aware scanner for duplicate members in QML files.
#
# Why: a QML object that declares the same function, signal handler, property or id twice does not load
# ("page loading failed" / white screen on the device), and qmllint-qt5 does not report it. This
# scanner tokenizes the file (strings, comments, regex and template literals are skipped), parses the
# QML object tree and checks every object scope on its own, so the same handler name in two sibling
# objects, keys of JS object literals and code inside function bodies are not flagged.
#
# Reports per object scope: duplicate `function`, `signal`, `property` declarations (one name space,
# as in QML), duplicate bindings/handlers (`onXxxChanged:`, `Component.onCompleted:`, `width:` ...),
# and duplicate `id:` within one component (ids are per document; an inline `Component {}` or an
# implicit component like `delegate:` starts its own id space).
#
# Usage: dupscan.py FILE.qml...       exit 1 if any duplicate is found, 2 on a parse error
#        dupscan.py --tree DIR        all *.qml below DIR, skipping DIR/modules (vendored code)
import os
import re
import sys

IDENT_START = re.compile(r'[A-Za-z_$]')
IDENT_CHAR = re.compile(r'[A-Za-z0-9_$]')
# After these tokens a "/" starts a regular expression, otherwise it is a division.
REGEX_PREV = set('(,=:[!&|?{};+-*%<>~^') | {'return', 'typeof', 'case', 'do', 'else', 'in', 'of', 'new', 'delete', 'void', 'throw', None}
# A line ending in one of these (or the next line starting with one) continues a binding expression.
CONTINUE_OPS = set('.?:+-*/%&|=<>,!^~([')
# Properties whose object value is an implicit Component (own id space).
COMPONENT_KEYS = {'delegate', 'header', 'footer', 'highlight', 'sourceComponent', 'section.delegate', 'component'}


class ParseError(Exception):
    pass


class Tok:
    __slots__ = ('kind', 'val', 'line', 'nl')

    def __init__(self, kind, val, line, nl):
        self.kind, self.val, self.line, self.nl = kind, val, line, nl   # nl: a newline precedes the token

    def __repr__(self):
        return '%s(%r)@%d' % (self.kind, self.val, self.line)


def tokenize(src):
    toks = []
    i, n, line, nl = 0, len(src), 1, True
    prev = None
    while i < n:
        c = src[i]
        if c == '\n':
            line += 1; nl = True; i += 1; continue
        if c in ' \t\r\f\ufeff':
            i += 1; continue
        if src.startswith('//', i):
            j = src.find('\n', i); i = n if j < 0 else j; continue
        if src.startswith('/*', i):
            j = src.find('*/', i + 2)
            if j < 0: raise ParseError('unterminated comment at line %d' % line)
            line += src.count('\n', i, j); i = j + 2; continue
        start_line = line
        if c in '"\'':
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == '\\': j += 1
                elif src[j] == '\n': raise ParseError('newline in string at line %d' % line)
                j += 1
            if j >= n: raise ParseError('unterminated string at line %d' % line)
            toks.append(Tok('str', src[i:j + 1], start_line, nl)); i = j + 1
        elif c == '`':
            j, depth = i + 1, 0
            while j < n:
                if src[j] == '\\': j += 2; continue
                if src[j] == '\n': line += 1
                if src.startswith('${', j): depth += 1; j += 2; continue
                if src[j] == '}' and depth: depth -= 1
                elif src[j] == '`' and not depth: break
                j += 1
            if j >= n: raise ParseError('unterminated template literal at line %d' % start_line)
            toks.append(Tok('str', src[i:j + 1], start_line, nl)); i = j + 1
        elif c == '/' and (prev is None or prev.val in REGEX_PREV or (prev.kind == 'id' and prev.val in REGEX_PREV)):
            j, in_class = i + 1, False
            while j < n:
                ch = src[j]
                if ch == '\\': j += 2; continue
                if ch == '\n': raise ParseError('newline in regex at line %d' % line)
                if ch == '[': in_class = True
                elif ch == ']': in_class = False
                elif ch == '/' and not in_class: break
                j += 1
            j += 1
            while j < n and IDENT_CHAR.match(src[j]): j += 1
            toks.append(Tok('regex', src[i:j], start_line, nl)); i = j
        elif IDENT_START.match(c):
            j = i + 1
            while j < n and IDENT_CHAR.match(src[j]): j += 1
            toks.append(Tok('id', src[i:j], start_line, nl)); i = j
        elif c.isdigit():
            j = i + 1
            while j < n and (src[j].isalnum() or src[j] == '.'): j += 1
            toks.append(Tok('num', src[i:j], start_line, nl)); i = j
        else:
            toks.append(Tok('p', c, start_line, nl)); i += 1
        nl = False
        prev = toks[-1]
    toks.append(Tok('eof', None, line, True))
    return toks


def is_type_name(name):
    return name[:1].isupper()


class Scanner:
    def __init__(self, path, toks):
        self.path, self.t, self.i = path, toks, 0
        self.dups = []          # (line, message)
        self.id_scopes = [{}]

    def peek(self, k=0):
        return self.t[min(self.i + k, len(self.t) - 1)]

    def next(self):
        tok = self.t[self.i]; self.i += 1; return tok

    def expect(self, val):
        tok = self.next()
        if tok.val != val:
            raise ParseError('expected %r, got %r at line %d' % (val, tok.val, tok.line))
        return tok

    def skip_balanced(self):
        """Current token is an opening bracket: skip to after its partner."""
        pairs = {'{': '}', '(': ')', '[': ']'}
        stack = [pairs[self.next().val]]
        while stack:
            tok = self.next()
            if tok.kind == 'eof': raise ParseError('unbalanced bracket')
            if tok.kind == 'p':
                if tok.val in pairs: stack.append(pairs[tok.val])
                elif tok.val in ')]}':
                    if tok.val != stack.pop():
                        raise ParseError('mismatched %r at line %d' % (tok.val, tok.line))

    def dotted(self):
        parts = [self.next().val]
        while self.peek().val == '.' and self.peek(1).kind == 'id':
            self.next(); parts.append(self.next().val)
        return '.'.join(parts)

    def at_object(self):
        """Type name (possibly qualified, optional `on prop`) followed by `{`?"""
        k = 0
        if self.peek().kind != 'id': return False
        while self.peek(k + 1).val == '.' and self.peek(k + 2).kind == 'id': k += 2
        if not is_type_name(self.peek(k).val): return False
        if self.peek(k + 1).val == 'on' and self.peek(k + 2).kind == 'id':
            k += 2
            while self.peek(k + 1).val == '.' and self.peek(k + 2).kind == 'id': k += 2
        return self.peek(k + 1).val == '{'

    # ---- QML
    def parse_document(self):
        while self.peek().kind == 'id' and self.peek().val in ('import', 'pragma'):
            ln = self.peek().line
            while self.peek().kind != 'eof' and self.peek().line == ln: self.next()
        self.parse_object(key=None)
        while self.peek().val == ';': self.next()
        if self.peek().kind != 'eof':
            raise ParseError('trailing content at line %d' % self.peek().line)

    def parse_object(self, key):
        type_name = self.dotted()
        if self.peek().val == 'on':
            self.next(); self.dotted()
        own_ids = type_name == 'Component' or (key is not None and (key in COMPONENT_KEYS or key.endswith('.delegate')))
        if own_ids: self.id_scopes.append({})
        self.expect('{')
        self.parse_body({})
        self.expect('}')
        if own_ids: self.id_scopes.pop()

    def record(self, scope, key, tok, what):
        if key in scope:
            self.dups.append((tok.line, 'duplicate %s (first at line %d)' % (what, scope[key])))
        else:
            scope[key] = tok.line

    def parse_body(self, scope):
        while True:
            tok = self.peek()
            if tok.val == '}' or tok.kind == 'eof': return
            if tok.val in (';', ','): self.next(); continue
            if tok.kind != 'id':
                raise ParseError('unexpected %r at line %d' % (tok.val, tok.line))
            v = tok.val
            if v == 'id' and self.peek(1).val == ':':
                self.next(); self.next()
                name = self.next()
                ids = self.id_scopes[-1]
                if name.val in ids:
                    self.dups.append((name.line, 'duplicate id: %s (first at line %d)' % (name.val, ids[name.val])))
                else:
                    ids[name.val] = name.line
                continue
            if v == 'function' and self.peek(1).kind == 'id':
                self.next(); name = self.next()
                self.record(scope, ('member', name.val), name, 'member: function %s' % name.val)
                self.skip_balanced()                     # parameters
                if self.peek().val == ':':               # Qt 6 type annotation
                    self.next(); self.dotted()
                self.skip_balanced()                     # body
                continue
            if v == 'signal' and self.peek(1).kind == 'id':
                self.next(); name = self.next()
                self.record(scope, ('member', name.val), name, 'member: signal %s' % name.val)
                if self.peek().val == '(': self.skip_balanced()
                continue
            if v == 'enum' and self.peek(1).kind == 'id' and self.peek(2).val == '{':
                self.next(); self.next(); self.skip_balanced(); continue
            if v == 'component' and self.peek(1).kind == 'id' and self.peek(2).val == ':':
                self.next(); self.next(); self.next()
                self.id_scopes.append({})
                self.parse_object(key='component')
                self.id_scopes.pop()
                continue
            j = 0
            while self.peek(j).val in ('default', 'readonly', 'required') and self.peek(j + 1).kind == 'id': j += 1
            if self.peek(j).val == 'property' and self.peek(j + 1).kind == 'id':
                for _ in range(j + 1): self.next()
                self.dotted()                            # type
                if self.peek().val == '<':
                    self.next(); self.dotted(); self.expect('>')
                name = self.next()
                self.record(scope, ('member', name.val), name, 'member: property %s' % name.val)
                if self.peek().val == ':':
                    self.next()
                    self.record(scope, ('bind', name.val), name, 'binding: %s' % name.val)
                    self.parse_value(name.val)
                continue
            if self.at_object():
                self.parse_object(key=None)
                continue
            # binding, handler or grouped property
            key = self.dotted()
            nxt = self.peek()
            if nxt.val == ':':
                self.next()
                what = 'handler' if re.search(r'(^|\.)on[A-Z]', key) else 'binding'
                self.record(scope, ('bind', key), tok, '%s: %s' % (what, key))
                self.parse_value(key)
            elif nxt.val == '{':                         # grouped property: anchors { ... }
                self.next()
                self.parse_body({})
                self.expect('}')
            else:
                raise ParseError('unexpected %r after %r at line %d' % (nxt.val, key, nxt.line))

    def parse_value(self, key):
        tok = self.peek()
        if tok.val == '{':                               # JS block
            self.skip_balanced(); return
        if tok.val == '[':                               # list: objects or a JS array
            self.next()
            while self.peek().val != ']':
                if self.peek().kind == 'eof': raise ParseError('unterminated list')
                if self.at_object():
                    self.parse_object(key=key)
                else:
                    self.parse_expression(stop=',]')
                if self.peek().val == ',': self.next()
            self.next()
            self.parse_expression_tail()
            return
        if self.at_object():
            self.parse_object(key=key); return
        self.parse_expression(stop=';}')

    def parse_expression(self, stop):
        """Consume a JS expression up to a newline at bracket depth 0, or a stop char at depth 0."""
        first = True
        while True:
            tok = self.peek()
            if tok.kind == 'eof': return
            if tok.kind == 'p' and tok.val in stop: return
            if not first and tok.nl and stop == ';}':
                prev = self.t[self.i - 1]
                if not (prev.kind == 'p' and prev.val in CONTINUE_OPS) and not (tok.kind == 'p' and tok.val in CONTINUE_OPS):
                    return
            if tok.kind == 'p' and tok.val in '([{':
                self.skip_balanced()
            elif tok.kind == 'p' and tok.val in ')]':
                raise ParseError('unbalanced %r at line %d' % (tok.val, tok.line))
            else:
                self.next()
            first = False

    def parse_expression_tail(self):
        tok = self.peek()
        if not tok.nl and tok.kind == 'p' and tok.val in CONTINUE_OPS:
            self.parse_expression(stop=';}')


def scan_file(path):
    with open(path, encoding='utf-8') as f:
        src = f.read()
    s = Scanner(path, tokenize(src))
    s.parse_document()
    return sorted(s.dups)


def collect(args):
    files = []
    if args[:1] == ['--tree']:
        root = args[1]
        for d, dirs, names in os.walk(root):
            dirs[:] = sorted(x for x in dirs if os.path.join(d, x) != os.path.join(root, 'modules'))
            files += [os.path.join(d, x) for x in sorted(names) if x.endswith('.qml')]
    else:
        files = args
    return files


def main(argv):
    if not argv:
        print(__doc__ or 'usage: dupscan.py FILE.qml... | --tree DIR'); return 2
    files = collect(argv)
    found, errors = 0, 0
    for p in files:
        try:
            dups = scan_file(p)
        except ParseError as e:
            errors += 1
            print('%s: PARSE ERROR %s' % (p, e))
            continue
        for line, msg in dups:
            found += 1
            print('%s:%d: %s' % (p, line, msg))
    print('dupscan: %d files, %d duplicates, %d parse errors' % (len(files), found, errors))
    return 1 if found else (2 if errors else 0)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
