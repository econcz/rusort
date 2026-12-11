# rusort — Stable, Locale-Aware Sorting of Data Frames

**rusort** is the R version of the Stata command `usort` 2.0.0. It sorts a data frame **stably** (tied rows keep their original order), compares **numbers as numbers** and **text by the ICU collation rules of a locale** (through [stringi](https://stringi.gagolewski.com/)), places **missing values** first, last or among the ordinary values, moves rows that match **words** (exactly, as a substring or as a regular expression) to the **top** or the **bottom** of a key, and sorts a **subset of rows in place** while the other rows stay where they are. It reproduces the results of Stata's `usort` row for row.

The command is described in the help file of Stata's `usort` (Bolotov, 2024), see [Bibliography](#bibliography). rusort shares its rules with the Stata command and with the [other versions](#other-versions) for Python, Julia and MATLAB/Octave; the [R-specific differences](#r-specific-differences) are listed below. Changes between versions are listed in [NEWS.md](NEWS.md).

## Contents

- [Installation](#installation)
- [Quick Start](#quick-start)
- [How usort Works](#how-usort-works): [Order of the Values](#order-of-the-values), [Words That Come First or Last](#words-that-come-first-or-last), [Selected Rows and Groups](#selected-rows-and-groups), [Keys](#keys)
- [Examples](#examples):
  [1. Missing Values First](#1-missing-values-first),
  [2. Several Descending Keys](#2-several-descending-keys),
  [3. Sorting a Subset of Rows](#3-sorting-a-subset-of-rows),
  [4. Groups and a Substring That Comes First](#4-groups-and-a-substring-that-comes-first),
  [5. Numbers That Come First and Last](#5-numbers-that-come-first-and-last),
  [6. Factors](#6-factors),
  [7. A Regular Expression Regardless of Case](#7-a-regular-expression-regardless-of-case),
  [8. Sorting a Range of Rows](#8-sorting-a-range-of-rows),
  [9. Locales](#9-locales),
  [10. Missing Values and Descending Order](#10-missing-values-and-descending-order)
- [User Reference](#user-reference): [`usort()`](#sorted-data-usort), [`usort_order()`](#positions-usort_order), [conditions](#conditions)
- [Warnings and Troubleshooting](#warnings-and-troubleshooting)
- [Limitations](#limitations)
- [Speed](#speed)
- [R-Specific Differences](#r-specific-differences)
- [Other Versions](#other-versions)
- [What's New in 2.0.0](#whats-new-in-200)
- [Citing](#citing)
- [Acknowledgements](#acknowledgements)
- [Bibliography](#bibliography)
- [License](#license)

## Installation

```r
# install.packages("remotes")
remotes::install_github("econcz/rusort")
```

rusort requires R 4.3 or later and the package **stringi** (1.7.8 or later), which brings the ICU library that Stata's `ustrsortkey()` and `ustrsortkeyex()` use; the order of text is therefore the same as in Stata. The tests run with `testthat::test_local()` or `R CMD check`.

## Quick Start

```r
library(rusort)

d <- data.frame(make = c("VW Golf", "Audi", "AMC", NA, "VW Polo"),
                mpg = c(30, 25, 18, 22, 30))

usort(d, "-mpg make")                    # mpg descending, then make
usort(d, "make", first = "VW, pos")      # makes that contain VW first
usort(d, "make", subset = d$mpg > 20)    # only these rows move
usort_order(d, "-mpg make")              # the positions, for d[p, ]
```

`usort()` returns the sorted data frame, with its row names. `usort_order()` returns the integer positions `p` such that `d[p, ]` is sorted.

## How usort Works

### Order of the Values

- The sort is **stable**: rows with equal keys keep their original order.
- **Numbers** are compared as numbers, so that `-10 < -5 < -0.5 < 2`.
- **Text** is compared by the collation rules of a locale: letters first, then accents, then case, so that `čaj` comes before `Cesta` in English and after it in Czech.
- **Missing values** (`NA`, `NaN` and the empty string `""`) come **last** by default, or **first** with `mfirst = TRUE`. With `ignorem = TRUE` they are sorted as ordinary values: `""` before all other text, `NA` after all numbers.
- A **descending key** (`-name`) reverses the whole order of that key, missing values and words included: `"-x"` puts the missing values first, like Stata's `gsort -x, mfirst`.

### Words That Come First or Last

- `first` lists words whose rows come **first**, in the order of the words; `last` lists words whose rows come **last**, the first word very last. Within the rows of one word, and among the other rows, the values are sorted as usual.
- A word matches the **text** of a value: **exactly** (default), as a **substring** (`pos`, searched from the left, or `rpos`, from the right) or as a **regular expression** (`regex`, ICU syntax). The mode is given with `first_mode`/`last_mode` or, as in Stata, at the end of the string: `first = "VW, pos"`.
- `ignorecase = TRUE` matches the words regardless of case.
- In one string, words are separated by blanks, and a word with blanks is written in double quotes (`first = '"VW Golf" Audi'`); a character vector gives one word per element. Apostrophes and backslashes are kept (`O'Brien`, `\\d+`). An empty word (`""`) matches nothing.
- **Numbers** are matched as text, formatted with `fmt` (default `"%.15g"`), and, with an exact word, as numbers too (`first = "3"` matches `3`). **Factors** are matched by their labels.
- A **missing value** reads `"."` for the words, as in Stata (`first = "., pos"` moves the missing values first), unless `ignorem = TRUE`.

### Selected Rows and Groups

- `subset` (a logical vector with one value per row, or row positions) sorts **only the selected rows, among their own positions**; the other rows do not move. `NA` in a logical vector counts as `FALSE`, positions outside `1:nrow(data)` are ignored, and an empty subset sorts nothing.
- `by` sorts the rows **within groups**. The groups themselves are put in ascending order first, text by code point (byte order) as Stata's `sort` does. With both `by` and `subset`, all rows are put in group order and the selected rows are sorted within their groups.

### Keys

- `keys` is one string or a character vector of column names, each with an optional attached `+` (ascending, default) or `-` (descending): `"-mpg price"`.
- `*` and `?` wildcards are expanded (`"p*"`); repeated columns and the `by` columns are skipped.
- A sign followed by a blank (`"- mpg"`) is an error, as in Stata.

The order is computed from three numeric keys per column: a class (missing first, words that come first, ordinary values, words that come last, missing last), the rank of the word, and the value itself (numbers and factor codes) or its ICU collation rank (text, `stringi::stri_rank()`). For a descending column the three keys are negated. The keys and the original position are then sorted together with `order(..., method = "radix")`, which makes the sort stable.

## Examples

Each example below uses the 14 cars from Stata's `auto` data set and is self-contained; the output shown was produced by running it with rusort 2.0.0. The same examples are in the help file of Stata's `usort`.

```r
library(rusort)

cars <- data.frame(
    make = c("AMC Concord", "Buick Opel", "Cad. Deville", "Linc. Mark V",
             "Linc. Versailles", "Merc. Bobcat", "Merc. Zephyr",
             "Olds Starfire", "Pont. Sunbird", "Audi 5000", "Datsun 210",
             "Subaru", "VW Diesel", "VW Rabbit"),
    mpg = c(22, 26, 14, 12, 14, 22, 20, 24, 24, 17, 35, 35, 41, 25),
    price = c(4099, 4453, 11385, 13594, 13466, 3829, 3291, 4195, 4172,
              9690, 4589, 3798, 5397, 4697),
    rep78 = c(3, NA, 3, 3, 3, 4, 3, 1, 2, 5, 5, 5, 5, 4),
    foreign = factor(rep(c("Domestic", "Foreign"), c(9, 5))))
```

### 1. Missing Values First

```r
head(usort(cars, "rep78", mfirst = TRUE)[, c("make", "rep78")], 4)
```

```
           make rep78
2    Buick Opel    NA
8 Olds Starfire     1
9 Pont. Sunbird     2
1   AMC Concord     3
```

### 2. Several Descending Keys

```r
head(usort(cars, "-mpg -price")[, c("make", "mpg", "price")], 4)
```

```
         make mpg price
13  VW Diesel  41  5397
11 Datsun 210  35  4589
12     Subaru  35  3798
2  Buick Opel  26  4453
```

`usort_order(cars, "-mpg -price")[1:4]` returns `13 11 12 2`.

### 3. Sorting a Subset of Rows

Only the domestic cars are sorted; the foreign cars stay in rows 10–14.

```r
usort(cars, "-mpg -price",
      subset = cars$foreign == "Domestic")[, c("make", "mpg", "foreign")]
```

```
               make mpg  foreign
2        Buick Opel  26 Domestic
8     Olds Starfire  24 Domestic
9     Pont. Sunbird  24 Domestic
1       AMC Concord  22 Domestic
6      Merc. Bobcat  22 Domestic
7      Merc. Zephyr  20 Domestic
5  Linc. Versailles  14 Domestic
3      Cad. Deville  14 Domestic
4      Linc. Mark V  12 Domestic
10        Audi 5000  17  Foreign
11       Datsun 210  35  Foreign
12           Subaru  35  Foreign
13        VW Diesel  41  Foreign
14        VW Rabbit  25  Foreign
```

### 4. Groups and a Substring That Comes First

Within each group, the makes that contain `VW` come first.

```r
usort(cars, "make", by = "foreign",
      first = "VW, pos")[, c("make", "foreign")]
```

```
               make  foreign
1       AMC Concord Domestic
2        Buick Opel Domestic
3      Cad. Deville Domestic
4      Linc. Mark V Domestic
5  Linc. Versailles Domestic
6      Merc. Bobcat Domestic
7      Merc. Zephyr Domestic
8     Olds Starfire Domestic
9     Pont. Sunbird Domestic
13        VW Diesel  Foreign
14        VW Rabbit  Foreign
10        Audi 5000  Foreign
11       Datsun 210  Foreign
12           Subaru  Foreign
```

### 5. Numbers That Come First and Last

Repair record 3 comes first and 1 last; the missing value stays last.

```r
usort(cars, "rep78", first = "3", last = "1")[, c("make", "rep78")]
```

```
               make rep78
1       AMC Concord     3
3      Cad. Deville     3
4      Linc. Mark V     3
5  Linc. Versailles     3
7      Merc. Zephyr     3
9     Pont. Sunbird     2
6      Merc. Bobcat     4
14        VW Rabbit     4
10        Audi 5000     5
11       Datsun 210     5
12           Subaru     5
13        VW Diesel     5
8     Olds Starfire     1
2        Buick Opel    NA
```

### 6. Factors

A factor is matched by its label (Stata: by its value label) and sorted by the order of its levels.

```r
head(usort(cars, "foreign", first = "Foreign")[, c("make", "foreign")], 3)
```

```
         make foreign
10  Audi 5000 Foreign
11 Datsun 210 Foreign
12     Subaru Foreign
```

### 7. A Regular Expression Regardless of Case

```r
head(usort(cars, "make", first = "^(linc|merc), regex",
           ignorecase = TRUE)[, "make", drop = FALSE], 5)
```

```
              make
4     Linc. Mark V
5 Linc. Versailles
6     Merc. Bobcat
7     Merc. Zephyr
1      AMC Concord
```

### 8. Sorting a Range of Rows

The first ten rows are sorted by price (Stata: `usort price in 1/10`); rows 11–14 do not move.

```r
usort(cars, "price", subset = 1:10)[, c("make", "price")]
```

```
               make price
7      Merc. Zephyr  3291
6      Merc. Bobcat  3829
1       AMC Concord  4099
9     Pont. Sunbird  4172
8     Olds Starfire  4195
2        Buick Opel  4453
10        Audi 5000  9690
3      Cad. Deville 11385
5  Linc. Versailles 13466
4      Linc. Mark V 13594
11       Datsun 210  4589
12           Subaru  3798
13        VW Diesel  5397
14        VW Rabbit  4697
```

### 9. Locales

The same words in three locales:

```r
w <- data.frame(w = c("Zebra", "čaj", "Hrad", "Ångström", "Chata", "Cesta"))
for (l in c("en_US", "cs_CZ", "sv_SE"))
    cat(l, ":", usort(w, "w", locale = l)$w, "\n")
```

```
en_US : Ångström čaj Cesta Chata Hrad Zebra
cs_CZ : Ångström Cesta čaj Hrad Chata Zebra
sv_SE : čaj Cesta Chata Hrad Zebra Ångström
```

In Czech, `č` follows `c` and `ch` follows `h`; in Swedish, `Å` follows `z`.

### 10. Missing Values and Descending Order

```r
x <- data.frame(x = c(3, NA, -1, 2))
usort(x, "x")$x                    # -1  2  3 NA
usort(x, "x", mfirst = TRUE)$x     # NA -1  2  3
usort(x, "-x")$x                   # NA  3  2 -1
```

## User Reference

### Sorted Data: `usort()`

```r
usort(data, keys, ...)
```

Returns `data[usort_order(data, keys, ...), , drop = FALSE]`, the sorted data frame (or tibble) with its row names. The options `...` are those of `usort_order()`.

### Positions: `usort_order()`

```r
usort_order(data, keys, by = NULL, subset = NULL, first = NULL,
            last = NULL, first_mode = "exact", last_mode = "exact",
            ignorecase = FALSE, mfirst = FALSE, mlast = FALSE,
            ignorem = FALSE, locale = NULL, strength = NULL,
            case_first = NULL, case_level = NULL, normalization = NULL,
            numeric = NULL, alternate_shifted = NULL, french = NULL,
            fmt = "%.15g", collate = NULL)
```

**Arguments**

- `data` : *data.frame*<br>
  The data. Columns may be numeric, integer, logical, character, factor, `Date`, `POSIXt` or `difftime`.
- `keys` : *character*<br>
  Column names with an optional attached `+` or `-`; wildcards `*` and `?`.
- `by` : *character*<br>
  Group columns; the rows are sorted within the groups.
- `subset` : *logical or integer*<br>
  Only these rows are sorted, among their own positions. A logical vector must have one value per row; `NA` counts as `FALSE`. Positions outside `1:nrow(data)` are ignored.
- `first`, `last` : *character*<br>
  Words whose rows come first or last; one string may end in `", pos"`, `", rpos"` or `", regex"`.
- `first_mode`, `last_mode` : *`"exact"`, `"pos"`, `"rpos"` or `"regex"`*<br>
  How the words are matched (Stata's names `strpos`, `ustrpos`, `strrpos`, `ustrrpos`, `regexm` and `ustrregexm` are accepted too).
- `ignorecase` : *logical*<br>
  Match the words regardless of case.
- `mfirst`, `mlast`, `ignorem` : *logical*<br>
  Missing values first, last (default) or sorted as ordinary values (they are then not matched by the words).
- `locale` : *character*<br>
  An ICU locale such as `"cs_CZ"`. Default: `"en_US"` (the root rules).
- `strength` (1–5), `case_first` (`"off"`, `"upper"`, `"lower"`), `case_level`, `normalization`, `numeric`, `alternate_shifted`, `french` (logical)<br>
  ICU collator settings, as in Stata's `ustrsortkeyex()` (see `stringi::stri_opts_collator()`).
- `fmt` : *character*<br>
  The `sprintf()` format of numbers matched as text; default `"%.15g"`.
- `collate` : *function*<br>
  A function that returns sort keys for a character vector, used instead of ICU.

**Value**

An integer vector `p` such that `data[p, ]` is sorted.

### Conditions

Invalid calls signal a condition of class `usort_error` (also `error`), before anything is sorted:

```r
tryCatch(usort(cars, "- mpg"), usort_error = function(e) conditionMessage(e))
#> [1] "a sign must be attached to a name: '-'"
```

## Warnings and Troubleshooting

The messages of `usort_error` are:

- `mfirst and mlast may not be combined`;
- `a sign must be attached to a name: '-'` (a detached sign, as in `"- mpg"`);
- `variable y not found` (a key or `by` column that does not exist);
- `first: mode must be exact, pos, rpos or regex` and `first: invalid regular expression '('`;
- `strength must be 1 to 5`, `case_first must be 'off', 'upper' or 'lower'`, `invalid format '...'`;
- `subset must have one value per row` and `data must be a data frame`.

| Symptom | Cause | What to do |
|---|---|---|
| `first = "0.5, pos"` matches other rows than in Stata | Stata formats numbers with `%21.0g` (`.5`), rusort with `%.15g` (`0.5`) | pass `fmt` or match exactly |
| A word with blanks does not match | words in one string are split at blanks | put it in double quotes or pass a character vector |
| A factor is not sorted alphabetically | factors are sorted by the order of their levels, as Stata sorts value-labeled variables by their values | sort `as.character(x)` or reorder the levels |

## Limitations

- There is one kind of missing value; Stata's `.a`–`.z` have no equivalent.
- Stata's value labels correspond to factors; other mapped labels are not read.
- The sort is done in memory; `usort()` returns a new data frame and there is no "sorted by" flag.
- Regular expressions use the ICU syntax of stringi, as Stata's `ustrregexm()` does.

## Speed

Seconds for one million rows (best of three; Apple M5 Max, R 4.5). `x` is a number with 1% missing values, `s` a random eight-letter string, `g` a group number 0–99.

| Case | base `order()` | rusort 2.0.0 | Stata `sort`/`gsort` | Stata `usort` 2.0.0 |
|---|---:|---:|---:|---:|
| `x` ascending | 0.011 | 0.072 | 0.180 | 0.186 |
| `x` descending | | 0.072 | 0.379 | 0.275 |
| `s` ascending | 0.093 | 1.225 | 0.168 | 0.517 |
| `s` descending | | 1.298 | 0.306 | 0.656 |
| `g` ascending, `x` descending | | 0.144 | 0.442 | 0.317 |
| `x` by `g` | | 0.152 | | 0.338 |
| `x` for half of the rows | | 0.034 | | 0.528 |
| `s` with `first = "a, pos"` | | 1.230 | | 0.720 |

Numbers are sorted faster than by Stata. Text is slower than base `order()`, which compares bytes, because every string gets an ICU collation rank (`stringi::stri_rank()`).

## R-Specific Differences

- Positions in `subset` are 1-based; positions outside `1:nrow(data)` are ignored (Python counts negative positions from the end).
- `fmt` defaults to `"%.15g"` (Stata: `%21.0g`), so `0.5` reads `0.5` rather than `.5`.
- `Date`, `POSIXt` and `difftime` columns are compared as numbers; logical columns as 0 and 1.
- Words may be given as one string (split at blanks, as in Stata) or as a character vector.

## Other Versions

The same command, with the same rules and the same examples, exists for:

- **Stata**: [usort](https://github.com/econcz/stata-usort) 2.0.0 (SSC: `ssc install usort`);
- **Python**: [pyusort](https://github.com/econcz/pyusort) (pandas);
- **Julia**: [USort.jl](https://github.com/econcz/USort.jl) (Tables.jl-like columns, NamedTuples, DataFrames);
- **MATLAB and GNU Octave**: [musort](https://github.com/econcz/musort) (tables and structures).

## What's New in 2.0.0

- First version: a port of the Stata command `usort` 2.0.0.
- Words keep apostrophes and backslashes (e.g. `O'Brien`, `a\b`).
- A missing value reads `"."` for the words unless `ignorem = TRUE`, as in Stata.
- An empty subset sorts nothing; subset positions outside the data are ignored.
- Text `by` groups are ordered by code point (byte order), as Stata's `sort`.
- Numbers are formatted as text only when words are given.

## Citing

If you use usort in your work, please cite

> Bolotov, I. (2024). USORT: Stata module to perform locale-based ascending and descending sort that supports conditional statements, observation ranges, and user-defined handling of substrings and missing values. Statistical Software Components S459385, Boston College Department of Economics. https://ideas.repec.org/c/boc/bocode/s459385.html

and the version of the package you used (`packageVersion("rusort")`):

rusort, version 2.0.0: Stable, locale-aware sorting of data frames [R package]. [https://github.com/econcz/rusort](https://github.com/econcz/rusort)

```bibtex
@software{rusort,
  author  = {Bolotov, Ilya},
  title   = {rusort: Stable, Locale-Aware Sorting of Data Frames},
  version = {2.0.0},
  url     = {https://github.com/econcz/rusort}
}
```

## Acknowledgements

The preparation of version 2.0.0 — code, tests and documentation — was assisted by Claude (Anthropic), an AI assistant.

## Bibliography

- Bolotov, I. (2024). USORT: Stata module to perform locale-based ascending and descending sort. Statistical Software Components S459385, Boston College Department of Economics.
- Gagolewski, M. (2022). stringi: Fast and portable character string processing in R. *Journal of Statistical Software*, 103(2), 1–59.
- Unicode Consortium. *Unicode Technical Standard #10: Unicode Collation Algorithm*. https://www.unicode.org/reports/tr10/

## License

MIT License — see the [LICENSE](LICENSE) file.
