# Calculator

[← back to the README](../README.md)

![Calculator](screenshots/calculator.png)

`apps/calculator` (`rebreeze-calculator`) is a calculator in the look of the
other ReBreeze apps, laid out like the Windows 11 Calculator: **☰** opens the
navigation with the modes and converters, the name of the page beside it,
the display on top and the keypad below, which grows with the window. In a
wide window history and memory stand beside it; in a narrow one the clock
button (Ctrl+H) or **M˅** lays them over the keypad.

- **Standard**: %, CE, C, ⌫, 1/x, x², √x and the four operations. Like
  Windows, every operator works on the running total (2 + 3 × 4 = 20);
  200 + 10 % is 20, so 200 + 10 % = 220. Pressing = again repeats the last
  operation (5 + = = gives 15).
- **Scientific**: brackets and precedence (2 + 3 × 4 = 14, powers from right
  to left), π and e, x², x³, xʸ, √x, ∛x, ʸ√x, 10ˣ, 2ˣ, eˣ, log, ln, logᵧx,
  n! (the gamma function for fractions), |x|, exp (× 10ʸ), mod, and the
  2ⁿᵈ key for the second functions. *Trigonometry* has sin, cos, tan, sec,
  csc, cot, their inverses, hyperbolic and inverse hyperbolic forms;
  *Function* has ⌊x⌋, ⌈x⌉ and a random number. **DEG / RAD / GRAD** chooses
  the angle unit (F3, F4, F5): whole quarters are exact (sin 180° = 0,
  tan 90° is an error). **F-E** shows results in scientific notation.
- **Programmer**: the number in HEX, DEC, OCT and BIN at once; a click on a
  base types in it (F5–F8). Word size QWORD, DWORD, WORD or BYTE (numbers
  wrap around as two's complement), A–F in hexadecimal, AND, OR, XOR, NOT,
  NAND, NOR, shifts left and right (arithmetic, logical or rotating),
  integer division and remainder. Precedence is the one of C.
- **Date calculation**: the difference between two dates in years, months,
  weeks and days and in days altogether, or a date plus or minus years,
  months and days. The dates are picked in a month calendar.
- **Converters**: length, area, volume, weight and mass, temperature,
  speed, time, data (decimal and binary prefixes, bits), energy, pressure
  and angle. The value being typed is in bold; a click on the other one
  types there. The units of each converter are remembered.
- **History and memory**: a click on a result takes it back into the
  calculator, with its expression. MS stores, MR recalls, M+ and M− add to
  and subtract from the newest memory; under the pointer every memory has
  its own MC, M+ and M−. The bin empties the list. Programmer keeps a
  history of its own.
- **Errors**: “Cannot divide by zero”, “Result is undefined” (0 ÷ 0),
  “Invalid input” (√−1, log 0, tan 90°) and “Overflow” (beyond 10⁹⁹⁹⁹).
  Only digits, C, CE and ⌫ work then; they start afresh.
- **Settings**: the app's own title bar (rounded corners, Windows 11 window
  buttons, like Files and Terminal) or the system's; a list of the
  keyboard shortcuts.

## Exact arithmetic

Numbers are decimal (`src/decimal.cpp`): 40 significant digits inside, 16
shown in Standard and 32 in Scientific. Adding, subtracting, multiplying,
dividing, integer powers, square roots of exact squares and the converters
are exact in decimal digits – 0.1 + 0.2 is 0.3, 1 ÷ 3 × 3 is 1, 2⁶⁴ is
18,446,744,073,709,551,616 and 1 inch is exactly 2.54 cm (units are exact
decimal factors or fractions, so 36 km/h is exactly 10 m/s). Functions
without an exact decimal result (sine, logarithms, non-integer powers) are
computed in `long double` and rounded to 17 significant digits.

## Keyboard

| Key | |
|---|---|
| 0–9, `.` or `,` | digits and the decimal point |
| `+ - * /`, Enter or `=` | operations and the result |
| Esc, Del, Backspace | C, CE, ⌫ |
| F9 | ± |
| `r`, `q`, `@`, `%` | 1/x, x², √x, percent (mod in Scientific and Programmer) |
| `(` `)` `^` `!` `#` | brackets, power, factorial, cube |
| `s o t`, `l n`, `p e` | sin, cos, tan, log, ln, π, e (Scientific) |
| `x`, `y`, `v` | exp, xʸ, F-E (Scientific) |
| `& \| ^ ~ < >`, A–F | AND, OR, XOR, NOT, shifts, hex digits (Programmer) |
| Ctrl+M, R, P, Ctrl+Shift+M, L | MS, MR, M+, M−, MC (Ctrl+Q quits) |
| Ctrl+C, Ctrl+V | copy the number, paste a number or an expression (`12.5*(3+4)=`) |
| Alt+1 … Alt+4 | Standard, Scientific, Programmer, Date calculation |
| Ctrl+H, Ctrl+Shift+D | history, clear history |

Pasting understands both “1,234.5” and “1.234,5”, and spaces as group
separators.

```bash
./calculator.sh run         # build in the toolbox and start it
./calculator.sh install     # install to ~/.local
./calculator.sh uninstall
./calculator.sh test [shots]   # the engine test, then the window in dark, light and German
```

`./calculator.sh test` runs `enginetest` (decimal arithmetic, all three
modes with their keys, memory, history, pasting, converters, dates) and
`apps/calculator/tests/run.sh` three times. That window test runs in a
throw-away session (nested KWin, private D-Bus, configuration and runtime
folder with a plain `doc` file) with glass on over a test wallpaper; it
types on the keyboard and goes through every page. `REBREEZE_TEST_SCHEME`,
`REBREEZE_TEST_LANGUAGE` and `REBREEZE_TEST_GLASS=off` switch scheme,
language and glass.
