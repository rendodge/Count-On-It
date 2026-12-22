#!/usr/bin/env python3
"""
Build the COUNT ON-IT suite.

IJ1 has no include mechanism, so each tool in src/ carries a //@@COILIB@@ marker
and this script splices src/COILib.ijm in at that point.  The result is a single
self-contained .ijm per tool: one file to drop in Fiji's plugins folder, while
there is still only one copy of each helper in source.

It also lints for the bug class that caused most of the v2 defects: a bare
variable name used as a value inside a run() options string.  IJ1 does not
substitute variables there.  It passes the name through literally, the command
falls back to a remembered value, and nothing is reported.  That is why
Croptactular rotated every image by 15 degrees instead of the measured angle,
and why resize() never resized.

Usage:
    python3 build.py              # build into dist/ and lint
    python3 build.py --install    # ... and copy into Fiji's plugins folder
    python3 build.py --lint-only  # check source without writing anything
"""

import argparse
import re
import shutil
import sys
from pathlib import Path

import os
import platform


def find_fiji() -> Path | None:
    """Where Fiji lives on this machine.

    Checked in order: the COI_FIJI environment variable, then the usual place
    for this operating system. Nothing here is specific to the machine the
    suite was written on - set COI_FIJI if yours is somewhere else.
    """
    env = os.environ.get("COI_FIJI")
    if env:
        return Path(env)

    system = platform.system()
    candidates = []
    if system == "Darwin":
        candidates = [Path("/Applications/Fiji.app"), Path.home() / "Fiji.app",
                      Path("/Applications/Fiji/Fiji.app")]
    elif system == "Windows":
        candidates = [Path("C:/Fiji.app"), Path("C:/Program Files/Fiji.app"),
                      Path.home() / "Fiji.app"]
    else:
        candidates = [Path.home() / "Fiji.app", Path("/opt/Fiji.app"),
                      Path("/usr/local/Fiji.app")]
    for c in candidates:
        if c.is_dir():
            return c
    return None


def fiji_launcher(app: Path) -> Path | None:
    """The launcher inside a Fiji installation, whatever it is called here."""
    names = [
        "Contents/MacOS/ImageJ-macosx", "Contents/MacOS/fiji-macos",
        "ImageJ-linux64", "fiji-linux-x64", "ImageJ-win64.exe", "fiji-windows-x64.exe",
    ]
    for n in names:
        p = app / n
        if p.exists():
            return p
    return None


HERE = Path(__file__).resolve().parent
SRC = HERE / "src"
DIST = HERE / "dist"

LIB = "COILib.ijm"
MARKER = "//@@COILIB@@"

# ImageJ shows a plugins-folder macro under its filename with underscores turned
# into spaces, so Croptactular.ijm is built as Croptactular_.ijm.
def built_name(stem: str) -> str:
    return f"{stem}_.ijm"


# ------------------------------------------------------------------ linting --

# Values that are legitimately bare words in an ImageJ options string.  Kept
# short on purpose: the real test below is whether the word is a variable in
# this same file, which is far more precise than trying to enumerate every
# ImageJ keyword.
RUN_CALL = re.compile(r'run\s*\(\s*"(?P<cmd>[^"]*)"\s*,\s*(?P<args>.*)', re.S)
STRING_LIT = re.compile(r'"((?:[^"\\]|\\.)*)"')
KEY_VALUE = re.compile(r'(\w+)=([A-Za-z_]\w*)')

ASSIGNMENT = re.compile(r'(?<![=!<>])\b([A-Za-z_]\w*)\s*=(?!=)')
FUNC_PARAMS = re.compile(r'function\s+\w+\s*\(([^)]*)\)')
# Macro functions that write their results into caller-named variables.
OUT_PARAMS = re.compile(
    r'\b(?:getLine|getSelectionBounds|getDimensions|getCursorLoc|getStatistics|'
    r'getDateAndTime|getSelectionCoordinates|getMinAndMax)\s*\(([^)]*)\)'
)


def collect_variables(text: str) -> set:
    """Every name that is written to anywhere in this file."""
    names = set(ASSIGNMENT.findall(text))
    for params in FUNC_PARAMS.findall(text):
        names.update(p.strip() for p in params.split(",") if p.strip())
    for params in OUT_PARAMS.findall(text):
        names.update(p.strip() for p in params.split(",") if p.strip().isidentifier())
    names.discard("")
    return names


def strip_comments(line: str) -> str:
    return line.split("//")[0]


FUNC_DEF = re.compile(r'^\s*function\s+([A-Za-z_]\w*)\s*\(', re.M)


def split_args(text: str, start: int):
    """Split the argument list of a call whose '(' is at `start`.

    Returns (list_of_argument_strings, index_after_closing_paren), or None if
    the parentheses never close. Quote- and nesting-aware.
    """
    depth, i, args, current, in_str = 0, start, [], "", False
    while i < len(text):
        c = text[i]
        if in_str:
            current += c
            if c == "\\":
                if i + 1 < len(text):
                    current += text[i + 1]
                    i += 1
            elif c == '"':
                in_str = False
        elif c == '"':
            in_str = True
            current += c
        elif c == "(":
            depth += 1
            if depth > 1:
                current += c
        elif c == ")":
            depth -= 1
            if depth == 0:
                args.append(current)
                return args, i + 1
            current += c
        elif c == "," and depth == 1:
            args.append(current)
            current = ""
        else:
            current += c
        i += 1
    return None


RETURN_STMT = re.compile(r'\breturn\b([^;]*);')


def string_returning(text: str) -> set:
    """User functions that can return a string.

    Heuristic: a function whose body has a `return` carrying a double quote, or
    returning a call to another such function. Good enough to tell coiVersion()
    from coiFreshLaunch(), which is the distinction that matters - the IJ1 trap
    below only bites for string returns.
    """
    names, bodies = set(), {}
    for m in FUNC_DEF.finditer(text):
        name = m.group(1)
        start = text.find("{", m.end())
        if start < 0:
            continue
        depth, i = 0, start
        while i < len(text):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        bodies[name] = text[start:i]

    for name, body in bodies.items():
        clean = strip_comments_block(body)
        returns = RETURN_STMT.findall(clean)
        if any('"' in r for r in returns):
            names.add(name)
            continue
        # `s = "\"" + s + "\""; ... return s;` - the quote is in the
        # ASSIGNMENT, not the return. coiCsvEscape and coiWellLabel are both
        # written this way, so both were invisible here, and every rule built
        # on this set was blind to them. Follow the returned variable back.
        for r in returns:
            var = r.strip().rstrip(";").strip()
            if not re.fullmatch(r"[A-Za-z_]\w*", var):
                continue
            assign = re.compile(rf'\b{re.escape(var)}\s*=\s*([^;\n]*)')
            if any('"' in a for a in assign.findall(clean)):
                names.add(name)
                break
    # one pass of propagation: returning another string function's result
    for name, body in bodies.items():
        for r in RETURN_STMT.findall(strip_comments_block(body)):
            if any(re.search(rf'\b{re.escape(s)}\s*\(', r) for s in names):
                names.add(name)
    return names


def strip_comments_block(text: str) -> str:
    return "\n".join(strip_comments(l) for l in text.split("\n"))


def lint_expression_starts(text: str, label: str) -> list:
    """An expression that STARTS with a string-returning user function.

    IJ1 parses it numerically and dies with "Numeric return value expected":

        v = strfn() + "a"      if(strfn() == "S")      return strfn() + "a"
        takes(strfn() + "a")

    A leading literal, or assigning the call first, avoids it. Built-in
    arguments are safe. See the session notes for the experiment.
    """
    strfns = string_returning(text)
    if not strfns:
        return []
    names = "|".join(sorted(map(re.escape, strfns), key=len, reverse=True))
    call = re.compile(rf'\b({names})\s*\(')
    flat = strip_comments_block(text)
    problems = []

    for m in call.finditer(flat):
        # Does this call OPEN an expression?
        before = flat[: m.start()].rstrip()
        if not before:
            continue
        opener = before[-1]
        starts_expression = opener in "=(,"
        if opener == "=" and before[-2:] in ("==", "!=", "<=", ">="):
            starts_expression = False
        if before.endswith("return"):
            starts_expression = True
        if not starts_expression:
            continue

        split = split_args(flat, m.end() - 1)
        if not split:
            continue
        after = flat[split[1]:].lstrip()
        if after[:1] in ("+", "=", "!", "<", ">", "-", "*", "/"):
            line = flat[: m.start()].count("\n") + 1
            problems.append(
                f"{label}:{line}: an expression starts with {m.group(1)}(...), which returns "
                f"a string, and continues with '{after[:2].strip()}'. IJ1 parses that "
                f'numerically and fails with "Numeric return value expected". Assign it to a '
                f'variable first, or start the expression with "" + .'
            )
    return problems


# `if`, `while` and `for` take a condition; everything else that looks like a
# call takes arguments, and IJ1 will not parse a comparison as one.
CONTROL = {"if", "while", "for", "switch", "case", "return"}
CALL_OPEN = re.compile(r'\b([A-Za-z_]\w*)\s*\(')
COMPARE = re.compile(r'(?<![<>=!])(<=|>=|==|!=|<|>)(?!=)')


def lint_comparison_args(text: str, label: str) -> list:
    """A comparison passed as a function argument.

        check("fits", b[0] + b[2] <= 150, 1);     // "')' expected"

    IJ1 takes neither a comparison as an argument nor an index on a call.
    Assign it first. Listed for a long time as a trap the linters did NOT
    catch; it has now cost two runs, so it is caught.

    Only the TOP level of the argument list is examined, so a comparison
    safely nested in a sub-expression's own parentheses is left alone.
    """
    flat = strip_comments_block(text)
    problems = []
    for m in CALL_OPEN.finditer(flat):
        if m.group(1) in CONTROL:
            continue
        span = split_args(flat, m.end() - 1)
        if not span:
            continue
        inner = flat[m.end():span[1] - 1]
        # Blank the CONTENTS of string literals first. Several messages here
        # read "Help > Update ImageJ...", and that > is text, not an operator -
        # it was the rule's first false positive.
        bare, in_str, esc = [], False, False
        for ch in inner:
            if esc:
                esc = False
                bare.append(" " if in_str else ch)
                continue
            if ch == "\\" and in_str:
                esc = True
                bare.append(" ")
                continue
            if ch == '"':
                in_str = not in_str
                bare.append('"')
                continue
            bare.append(" " if in_str else ch)
        inner = "".join(bare)
        # Blank out anything in deeper parentheses or brackets: a comparison
        # down there is its own expression and parses fine.
        top, depth = [], 0
        for ch in inner:
            if ch in "([":
                depth += 1
            elif ch in ")]":
                depth -= 1
            top.append(" " if depth > 0 else ch)
        hit = COMPARE.search("".join(top))
        if hit:
            line = flat[: m.start()].count("\n") + 1
            problems.append(
                f"{label}:{line}: {m.group(1)}(...) is passed a comparison "
                f"('{hit.group(1)}'). IJ1 will not parse one as an argument and "
                f"fails with \"')' expected\". Assign it to a variable first."
            )
    return problems


ELEM_ASSIGN = re.compile(r'\]\s*=(?!=)')


def lint_elem_compare(text: str, label: str) -> list:
    """A comparison assigned into an array element.

        ticks[i] = now[i] == 1;      // the macro stops with an error

    The same comparison assigned to a plain variable is fine, which is what
    makes this one easy to write. It reached a release: ticking "Change the
    advanced settings" in Gridiron 3.0.1 ended the run.

    Only the TOP level of the right-hand side is examined, so a comparison
    nested in its own parentheses is left alone, as is one inside a string.
    """
    # Blank string contents a line at a time; IJ1 strings do not span lines.
    flat = "\n".join(
        STRING_LIT.sub(lambda s: '"' + " " * (len(s.group(0)) - 2) + '"', l)
        for l in strip_comments_block(text).split("\n")
    )
    problems = []
    for m in ELEM_ASSIGN.finditer(flat):
        top, depth = [], 0
        for ch in flat[m.end():]:
            if ch in "([":
                depth += 1
            elif ch in ")]":
                depth -= 1
                if depth < 0:
                    break              # closes something opened before the '='
            elif ch in ";{}" and depth == 0:
                break
            top.append(" " if depth > 0 else ch)
        hit = COMPARE.search("".join(top))
        if hit:
            line = flat[: m.start()].count("\n") + 1
            problems.append(
                f"{label}:{line}: an array element is assigned a comparison "
                f"('{hit.group(1)}'). IJ1 will not parse that and the macro stops. "
                f"Set the element to false, then to true inside an if."
            )
    return problems


NEWARRAY = re.compile(r'\bnewArray\s*\(')


def lint_newarray_strings(text: str, label: str) -> list:
    """A string-returning user function in newArray's FIRST slot.

        vals = newArray(strfn(), "a", "b");     // "Numeric return value expected"

    Same cause as lint_expression_starts - IJ1 decides how to parse an
    expression from how it starts - but that rule only fires when an operator
    follows the call, and here what follows is a comma. It cost a test run to
    find. A literal first, or the call assigned to a variable, both work.

    Only the first argument: a call in a later slot parses fine, because by
    then the expression's type is settled.
    """
    strfns = string_returning(text)
    if not strfns:
        return []
    names = "|".join(sorted(map(re.escape, strfns), key=len, reverse=True))
    first_arg = re.compile(rf'^\s*({names})\s*\(')
    flat = strip_comments_block(text)
    problems = []
    for m in NEWARRAY.finditer(flat):
        hit = first_arg.match(flat[m.end():])
        if hit:
            line = flat[: m.start()].count("\n") + 1
            problems.append(
                f"{label}:{line}: newArray's first argument is {hit.group(1)}(...), which "
                f"returns a string. IJ1 parses the whole call numerically and fails with "
                f'"Numeric return value expected". Assign it to a variable first, or put a '
                f"literal in the first slot."
            )
    return problems

COMPOUND = re.compile(r'([+\-*/])=\s*([A-Za-z_]\w*)\s*\(')


def lint_compound_assign(text: str, label: str) -> list:
    """`x += userfn()` is rejected by IJ1 with "'=' expected".

    `x += 2`, `x += arr[0]` and even `x += (userfn())` are all fine - it is a
    bare call as the right-hand side of a compound assignment that the parser
    will not take. Built-in calls are fine, so only user functions are flagged.
    """
    user = set(FUNC_DEF.findall(text))
    if not user:
        return []
    problems = []
    for lineno, raw in enumerate(strip_comments_block(text).split("\n"), 1):
        for op, name in COMPOUND.findall(raw):
            if name in user:
                problems.append(
                    f"{label}:{lineno}: '{op}= {name}(...)' - IJ1 rejects a bare user-function "
                    f"call after a compound assignment with \"'=' expected\". "
                    f"Write it out: x = x {op} {name}(...)."
                )
    return problems


def lint_nested_calls(text: str, label: str) -> list:
    """Catch the IJ1 parsing trap this project hit in Croptactular's CSV row.

    An argument to a USER-DEFINED function that BEGINS with a call to another
    user-defined function, and then continues with '+', is parsed in numeric
    mode. A string return then fails at run time with "Numeric return value
    expected" — which no amount of testing the functions separately reveals,
    because each is fine on its own. A leading "" fixes it.
    """
    user_funcs = set(FUNC_DEF.findall(text))
    if not user_funcs:
        return []

    flat = "\n".join(strip_comments(l) for l in text.split("\n"))
    problems, names = [], "|".join(sorted(map(re.escape, user_funcs), key=len, reverse=True))
    call = re.compile(rf'\b({names})\s*\(')

    for m in call.finditer(flat):
        split = split_args(flat, m.end() - 1)
        if not split:
            continue
        for arg in split[0]:
            stripped = arg.strip()
            inner = call.match(stripped)
            if not inner:
                continue
            # Does the argument continue past that inner call with a '+'?
            rest = split_args(stripped, inner.end() - 1)
            if rest and "+" in stripped[rest[1]:]:
                line = flat[: m.start()].count("\n") + 1
                problems.append(
                    f"{label}:{line}: {m.group(1)}(...) is passed an argument starting with "
                    f"{inner.group(1)}(...) followed by '+'. IJ1 parses that in numeric mode and "
                    f'fails with "Numeric return value expected". Start the argument with "" + .'
                )
    return problems


RETURN_CALL = re.compile(r'\breturn\s+([A-Za-z_]\w*)\s*\(')


def lint_return_call(text: str, label: str) -> list:
    """`return userfn(...)` — IJ1 parses the expression in NUMERIC mode.

    A string comes back as "Numeric return value expected" and an array as
    "Array expected", at the CALLER's line, naming a function that looks fine.
    Both have now reached a real plate. Built-in calls are safe, so only
    user-defined functions are flagged.

    The rule is blanket rather than restricted to string/array returns on
    purpose: `return coiSum(a) / n` happens to work because coiSum is numeric,
    but nothing stops someone making it return a string later, and the failure
    then appears somewhere else entirely. Assign, then return the variable.
    """
    user = set(FUNC_DEF.findall(text))
    if not user:
        return []
    problems = []
    for lineno, raw in enumerate(strip_comments_block(text).split("\n"), 1):
        for name in RETURN_CALL.findall(raw):
            if name not in user:
                continue
            problems.append(
                f"{label}:{lineno}: 'return {name}(...)' — IJ1 parses a return "
                f"expression in numeric mode, so a string return fails with "
                f'"Numeric return value expected" and an array with "Array '
                f'expected", reported at the CALLER. Assign it first: '
                f"v = {name}(...); return v;"
            )
    return problems


DIALOG_ADD = re.compile(r'Dialog\.add(Choice|Directory|String|Number|Checkbox|Slider)\s*\(')
DIALOG_GET = re.compile(r'Dialog\.get(Choice|String|Number|Checkbox|Slider)\s*\(')


def lint_dialog_order(text: str, label: str) -> list:
    """Each Dialog must retrieve exactly as many fields of each type as it adds.

    IJ1 keeps a SEPARATE queue per type — one for choices, one for strings
    (addDirectory included), one for numbers, one for checkboxes — and
    Dialog.getNumber() just pops the next number in the order they were added,
    regardless of where it sat in the dialog. Add a field in the middle and
    every later retrieval of that type silently shifts by one: no error, just
    the wrong value in the wrong variable for the rest of the run.

    Counting per type cannot prove the ORDER is right, but a count mismatch is
    the form this bug has actually taken here, and it is free to catch.
    """
    flat = strip_comments_block(text)
    problems = []
    # A dialog is opened either directly or through the panel helper, which
    # creates it in COILib and leaves the caller to add fields and show it.
    # Splitting only on Dialog.create put the panel steps' retrievals into the
    # previous dialog's block and reported three phantom mismatches.
    blocks = re.split(r'Dialog\.create|coiPanelOpen\s*\(', flat)
    for n, block in enumerate(blocks[1:], 1):
        body = block.split("Dialog.show")[0] if "Dialog.show" in block else block
        rest = block.split("Dialog.show", 1)[1] if "Dialog.show" in block else ""
        # Retrievals belong to this dialog until the next one is created.
        adds, gets = {}, {}
        for kind in DIALOG_ADD.findall(body):
            kind = "String" if kind == "Directory" else kind
            adds[kind] = adds.get(kind, 0) + 1
        for kind in DIALOG_GET.findall(rest):
            gets[kind] = gets.get(kind, 0) + 1
        # addCheckboxGroup adds one checkbox per LABEL, and the labels are an
        # array built at run time - so the number added is not knowable from
        # the source, and the matching retrievals are a loop rather than one
        # call per field. Counting cannot work either side. Skip just the
        # checkbox count for such a dialog rather than report a false
        # mismatch; every other type in it is still checked.
        if "addCheckboxGroup" in body:
            adds.pop("Checkbox", None)
            gets.pop("Checkbox", None)
        for kind in sorted(set(adds) | set(gets)):
            a, g = adds.get(kind, 0), gets.get(kind, 0)
            if a != g:
                problems.append(
                    f"{label}: dialog #{n} adds {a} {kind} field(s) but retrieves {g}. "
                    f"IJ1 pops each type in the order it was ADDED, so a mismatch "
                    f"silently shifts every later Dialog.get{kind}() by one."
                )
    return problems


# IJ1 built-ins that read like ordinary variable names and have actually been
# typed as one here. Assigning to any of these shadows the function: `round`
# broke round(), `is` broke getDimensions with "Variable expected" reported at
# the CALLER. Deliberately short - a long list would start flagging innocent
# names and get ignored.
RESERVED = {
    "is", "round", "floor", "abs", "log", "exp", "random", "split", "replace",
    "matches", "pow", "toString", "d2s", "parseInt", "parseFloat", "lengthOf",
    "indexOf", "lastIndexOf", "substring", "startsWith", "endsWith", "sqrt",
    "minOf", "maxOf", "getTitle", "getValue", "getWidth", "getHeight",
    "selectionType", "selectionName", "bitDepth", "nResults", "nImages",
    "nSlices", "screenWidth", "screenHeight", "isOpen", "isActive", "isNaN",
    "isKeyDown", "fromCharCode", "toLowerCase", "toUpperCase", "roiManager",
    "call", "eval", "wait", "print", "close", "open", "run", "exit",
    "PI", "NaN", "true", "false",
}


def lint_reserved_names(text: str, label: str) -> list:
    """A built-in's name used as a variable, which silently shadows it.

    `round = coiIndicator(...)` then breaks every later round(); `is` as the
    slice count from getDimensions fails with "Variable expected" at the
    CALLER, naming a line that looks fine. Both reached a real plate.
    """
    problems = []
    for lineno, raw in enumerate(strip_comments_block(text).split("\n"), 1):
        names = set(ASSIGNMENT.findall(raw))
        for params in OUT_PARAMS.findall(raw):
            names.update(p.strip() for p in params.split(",") if p.strip().isidentifier())
        for params in FUNC_PARAMS.findall(raw):
            names.update(p.strip() for p in params.split(",") if p.strip())
        for name in sorted(names & RESERVED):
            problems.append(
                f"{label}:{lineno}: '{name}' is an IJ1 built-in, and assigning to it "
                f"shadows the function. Rename the variable."
            )
    return problems


FUNC_SIG = re.compile(r'^\s*function\s+(\w+)\s*\(([^)]*)\)', re.M)


def lint_call_arity(text: str, label: str) -> list:
    """A user function called with the wrong number of arguments.

    IJ1 reports this as "N arguments expected" at RUN time, and only when the
    line actually executes — so in a GUI-bound function it surfaces on a real
    plate, half way through a batch. It is entirely checkable here.
    """
    sigs = {}
    for m in FUNC_SIG.finditer(text):
        params = [p.strip() for p in m.group(2).split(",") if p.strip()]
        sigs[m.group(1)] = len(params)
    if not sigs:
        return []

    flat = strip_comments_block(text)
    names = "|".join(sorted(map(re.escape, sigs), key=len, reverse=True))
    call = re.compile(rf'\b({names})\s*\(')
    problems, seen = [], set()

    for m in call.finditer(flat):
        before = flat[: m.start()].rstrip()
        if before.endswith("function"):
            continue                       # the definition itself
        split = split_args(flat, m.end() - 1)
        if not split:
            continue
        args = [a.strip() for a in split[0]]
        if args == [""]:
            args = []
        want = sigs[m.group(1)]
        if len(args) != want:
            line = flat[: m.start()].count("\n") + 1
            key = (m.group(1), line)
            if key in seen:
                continue
            seen.add(key)
            problems.append(
                f"{label}:{line}: {m.group(1)}() takes {want} argument(s) but is "
                f"called with {len(args)}. IJ1 only reports this when the line "
                f"runs, so in a GUI-bound function it surfaces on a real plate."
            )
    return problems


CALL_NAME = re.compile(r'(?:^|[^\w.])(?:[A-Za-z_]\w*\.)?([A-Za-z_]\w*)\s*\(')
NOT_A_CALL = {"if", "while", "for", "return", "function", "else", "print",
              "and", "or", "not"}


def imagej_function_names(app) -> set:
    """Macro function names ImageJ itself knows, read out of ij-*.jar.

    Taken from the constant pools of ij/macro/Functions.class and
    MacroConstants.class - every macro function name is a string literal
    there. Approximate (it also picks up unrelated identifiers) which is the
    right way round: a few extra names mean a missed warning, never a false
    one.
    """
    import zipfile
    jars = sorted((app / "jars").glob("ij-*.jar")) if app else []
    if not jars:
        return set()
    names = set()
    try:
        with zipfile.ZipFile(jars[-1]) as z:
            for member in ("ij/macro/Functions.class", "ij/macro/MacroConstants.class"):
                try:
                    blob = z.read(member)
                except KeyError:
                    continue
                for chunk in re.split(rb"[^\x20-\x7e]+", blob):
                    for word in re.findall(rb"[A-Za-z_][A-Za-z0-9_]{1,24}", chunk):
                        names.add(word.decode())
    except Exception:
        return set()
    return names


def lint_unknown_calls(text: str, label: str, known: set) -> list:
    """A call to something neither defined here nor known to ImageJ.

    IJ1 reports this as "Undefined identifier" at RUN time, so a typo in a
    GUI-bound function reaches a real plate. Skipped entirely when the name
    table could not be read, rather than guessed at.
    """
    if not known:
        return []
    mine = set(FUNC_DEF.findall(text))
    problems, seen = [], set()
    for lineno, raw in enumerate(strip_comments_block(text).split("\n"), 1):
        # String contents first: an instruction like "round colony(s)" or
        # "Plate diameter (mm)" otherwise reads as a call to colony() or
        # diameter(). Every false positive on the first run was one of these.
        raw = STRING_LIT.sub('""', raw)
        for name in CALL_NAME.findall(raw):
            if name in mine or name in known or name in NOT_A_CALL:
                continue
            if name in seen:
                continue
            seen.add(name)
            problems.append(
                f"{label}:{lineno}: '{name}(...)' is neither defined here nor a "
                f"function ImageJ knows. IJ1 reports that at run time, so in a "
                f"GUI-bound function it reaches a real plate."
            )
    return problems


def lint(text: str, label: str) -> list:
    """Find bare variable names used as values in run() option strings."""
    variables = collect_variables(text)
    problems = []

    for lineno, raw in enumerate(text.split("\n"), 1):
        line = strip_comments(raw)
        m = RUN_CALL.search(line)
        if not m:
            continue
        # Only the literal chunks matter.  A value supplied by concatenation
        # ("angle=" + a) leaves an empty value in the literal, which is correct.
        for literal in STRING_LIT.findall(m.group("args")):
            for key, value in KEY_VALUE.findall(literal):
                if value in variables:
                    problems.append(
                        f"{label}:{lineno}: run(\"{m.group('cmd')}\", ...) passes "
                        f"'{key}={value}' — '{value}' is a variable in this file, but IJ1 "
                        f"sends the name literally. Use \"{key}=\" + {value} + \" ...\"."
                    )
    return problems


# ----------------------------------------------------------------- building --

def assemble(tool: Path, lib_text: str) -> str:
    text = tool.read_text(encoding="utf-8")
    if MARKER not in text:
        raise SystemExit(f"{tool.name}: no {MARKER} marker — don't know where the library goes.")
    banner = (
        f"// ---------------------------------------------------------------------\n"
        f"// {LIB} inlined by build.py — DO NOT EDIT THIS FILE.\n"
        f"// Edit src/{LIB} and rebuild.\n"
        f"// ---------------------------------------------------------------------\n"
    )
    return text.replace(MARKER, banner + lib_text, 1)


def brace_depth(text: str) -> int:
    depth = 0
    for raw in text.split("\n"):
        code = strip_comments(raw)
        depth += code.count("{") - code.count("}")
    return depth


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--install", action="store_true",
                    help="also copy the built tools into Fiji's plugins folder")
    ap.add_argument("--fiji", type=Path, default=None,
                    help="path to Fiji.app (otherwise COI_FIJI, then the usual places)")
    ap.add_argument("--lint-only", action="store_true",
                    help="check source, write nothing")
    args = ap.parse_args()

    lib_path = SRC / LIB
    if not lib_path.exists():
        sys.exit(f"missing {lib_path}")
    lib_text = lib_path.read_text(encoding="utf-8")

    tools = sorted(p for p in SRC.glob("*.ijm") if p.name != LIB)
    if not tools:
        sys.exit(f"no tools in {SRC}")

    known = imagej_function_names(args.fiji or find_fiji())
    if not known:
        print("note: could not read ImageJ's function names; skipping that check")

    built, problems = {}, []
    for tool in tools:
        text = assemble(tool, lib_text)
        built[tool] = text
        problems += lint(text, tool.stem)
        problems += lint_nested_calls(text, tool.stem)
        problems += lint_expression_starts(text, tool.stem)
        problems += lint_newarray_strings(text, tool.stem)
        problems += lint_comparison_args(text, tool.stem)
        problems += lint_elem_compare(text, tool.stem)
        problems += lint_compound_assign(text, tool.stem)
        problems += lint_return_call(text, tool.stem)
        problems += lint_dialog_order(text, tool.stem)
        problems += lint_reserved_names(text, tool.stem)
        problems += lint_call_arity(text, tool.stem)
        problems += lint_unknown_calls(text, tool.stem, known)
        depth = brace_depth(text)
        if depth != 0:
            problems.append(f"{tool.stem}: braces do not balance (depth {depth:+d})")

    if problems:
        print("BUILD FAILED\n")
        for p in problems:
            print("  " + p)
        sys.exit(1)

    print(f"lint clean — {len(tools)} tool(s), {len(lib_text.splitlines())} library lines")

    if args.lint_only:
        print("lint only; nothing written.")
        return

    DIST.mkdir(exist_ok=True)
    for tool, text in built.items():
        out = DIST / built_name(tool.stem)
        out.write_text(text, encoding="utf-8")
        print(f"  dist/{out.name}  ({len(text.splitlines())} lines)")

    if args.install:
        app = args.fiji or find_fiji()
        if app is None or not (app / "plugins").is_dir():
            sys.exit(
                "Could not find Fiji. Pass --fiji /path/to/Fiji.app, or set COI_FIJI."
            )
        target = app / "plugins" / "Count-On-It"
        target.mkdir(parents=True, exist_ok=True)
        for tool in built:
            name = built_name(tool.stem)
            shutil.copy2(DIST / name, target / name)
            print(f"  installed {target / name}")
        print("\nFiji must be restarted, or Help > Refresh Menus, to pick up changes.")
    else:
        print("\nNot installed. Re-run with --install to copy into Fiji's plugins folder.")


if __name__ == "__main__":
    main()
