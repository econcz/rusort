# rusort 2.0.0

The R version of the Stata command `usort` 2.0.0. It sorts a data frame (or tibble) stably, with words that come first or last, placement of missing values, and in-place sorting of a subset of rows. Text is collated by ICU through stringi.

```r
library(rusort)
d <- data.frame(make = c("VW Golf", "Audi", "AMC", NA, "VW Polo"),
                mpg = c(30, 25, 18, 22, 30))
usort(d, "-mpg make")
usort(d, "make", first = "VW, pos")
usort(d, "make", subset = d$mpg > 20)
usort(d, "make", locale = "cs_CZ")
usort_order(d, "make")                   # the permutation only
```

The rules are the same in every version:

- **Stable:** tied rows keep their original order.
- **Values:** numbers are compared as numbers, and text by the collation rules of a locale.
- **Missing values** (and empty strings) come last. `mfirst` puts them first, and `ignorem` sorts them as ordinary values.
- **`first` / `last`:** words whose rows come first (in the order of the words) or last (the first word very last). A word matches exactly, as a substring (`pos`/`rpos`) or as a regular expression (`regex`), optionally regardless of case. Numbers are matched as text and as numbers; categories/factors are matched by their labels.
- **Descending keys** (`-name`) reverse the whole order of that key, missing values and words included.
- **`subset`:** only the selected rows are sorted, among their own positions; the other rows do not move.
- **`by`:** the rows are sorted within groups.
- **Invalid calls** (`mfirst` with `mlast`, a detached sign, an unknown column, a bad regular expression) raise an error, and the data are not changed.

Options: as in pyusort (`by`, `subset`, `first`, `last`, `first_mode`, `last_mode`, `ignorecase`, `mfirst`, `mlast`, `ignorem`, `locale` (default `en_US`, the root rules), the ICU settings of `stringi::stri_opts_collator`, `fmt`, `collate`).
