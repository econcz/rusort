# usort: stable, locale-aware sorting of a data frame (port of Stata usort)
#
# Rules shared by all ports (Stata, Python, R, Julia, MATLAB/Octave): the
# sort is stable; numbers are compared as numbers and strings by the ICU
# collation rules of a locale (stringi); missing values (NA, NaN and "")
# come last, or first with mfirst = TRUE, and ignorem = TRUE sorts them as
# ordinary values; first and last list words whose rows come first or last
# (missing values read "." unless ignorem = TRUE);
# a descending key (-name) reverses the whole order of that key; subset
# sorts only the selected rows among their own positions; by sorts within
# groups.

.usort_modes <- c(exact = "exact", pos = "pos", rpos = "rpos",
                  regex = "regex", strpos = "pos", ustrpos = "pos",
                  strrpos = "rpos", ustrrpos = "rpos", regexm = "regex",
                  ustrregexm = "regex")

.usort_stop <- function(...) {
    stop(structure(class = c("usort_error", "error", "condition"),
                   list(message = paste0(...), call = NULL)))
}

.usort_keys <- function(keys, columns, by) {
    tokens <- if (length(keys) == 1L) strsplit(trimws(keys), "\\s+")[[1L]]
              else as.character(keys)
    out <- list(name = character(), desc = logical())
    seen <- by
    for (tok in tokens) {
        m <- regmatches(tok, regexec("^([+-]?)(\\S.*)$", trimws(tok)))[[1L]]
        if (!length(m) || substr(m[3L], 1L, 1L) %in% c("+", "-"))
            .usort_stop("a sign must be attached to a name: '", tok, "'")
        nm <- m[3L]
        names <- if (grepl("[*?[]", nm))
                     grep(utils::glob2rx(nm), columns, value = TRUE)
                 else columns[columns == nm]
        if (!length(names)) .usort_stop("variable ", nm, " not found")
        for (cn in names) if (!(cn %in% seen)) {
            seen <- c(seen, cn)
            out$name <- c(out$name, cn)
            out$desc <- c(out$desc, m[2L] == "-")
        }
    }
    out
}

.usort_words <- function(spec, mode, option) {
    if (is.null(spec)) return(list(words = character(), mode = "exact"))
    if (is.character(spec) && length(spec) == 1L) {
        m <- regmatches(spec, regexec("^(.*?),\\s*([A-Za-z]+)\\s*$", spec,
                                      perl = TRUE))[[1L]]
        if (length(m) && tolower(m[3L]) %in% names(.usort_modes)) {
            spec <- m[2L]
            mode <- m[3L]
        }
        words <- scan(text = spec, what = "", quote = "\"", quiet = TRUE)
    } else {
        words <- as.character(spec)
    }
    mode <- unname(.usort_modes[tolower(mode)])
    if (length(mode) != 1L || is.na(mode))
        .usort_stop(option, ": mode must be exact, pos, rpos or regex")
    if (mode == "regex") for (w in words) {
        ok <- tryCatch({stringi::stri_detect_regex("", w); TRUE},
                       error = function(e) FALSE)
        if (!ok) .usort_stop(option, ": invalid regular expression '", w,
                             "'")
    }
    list(words = words, mode = mode)
}

.usort_column <- function(x, fmt, oc, collate, need_text = TRUE) {
    if (is.factor(x)) {
        k <- as.integer(x)
        miss <- is.na(k)
        return(list(k = ifelse(miss, 0, k), miss = miss,
                    text = as.character(x), nums = NULL, str = FALSE))
    }
    if (inherits(x, c("Date", "POSIXt", "difftime"))) {
        k <- as.numeric(x)
        miss <- is.na(k)
        return(list(k = ifelse(miss, 0, k), miss = miss,
                    text = ifelse(miss, NA_character_, format(x)),
                    nums = NULL, str = FALSE))
    }
    if (is.logical(x) || is.numeric(x)) {
        k <- as.numeric(x)
        miss <- is.na(k)
        return(list(k = ifelse(miss, Inf, k), miss = miss, # . largest
                    text = if (need_text) ifelse(miss, NA_character_,
                                                 sprintf(fmt, k)),
                    nums = k, str = FALSE))
    }
    x <- as.character(x)
    miss <- is.na(x) | x == ""
    text <- ifelse(miss, NA_character_, x)
    if (is.null(collate)) {
        k <- stringi::stri_rank(text, opts_collator = oc)
    } else {
        k <- rep(NA_real_, length(text))
        key <- collate(text[!miss])
        k[!miss] <- match(key, sort(unique(key), method = "radix"))
    }
    list(k = ifelse(miss, 0, k), miss = miss, text = text, nums = NULL,
         str = TRUE)
}

.usort_match <- function(text, nums, words, mode, ic) {
    out <- integer(length(text))
    ok <- !is.na(text)
    low <- if (ic) stringi::stri_trans_tolower(text) else text
    for (j in seq_along(words)) {
        w <- words[j]
        lw <- if (ic) stringi::stri_trans_tolower(w) else w
        hit <- switch(mode,
            exact = {
                h <- ok & low == lw
                v <- suppressWarnings(as.numeric(w))
                if (!is.null(nums) && !is.na(v))
                    h <- h | (!is.na(nums) & nums == v)
                h
            },
            regex = ok & stringi::stri_detect_regex(text, w,
                                                    case_insensitive = ic),
            ok & stringi::stri_detect_fixed(low, lw))
        hit[is.na(hit)] <- FALSE
        out[out == 0L & hit] <- j
    }
    out
}

#' Positions that sort a data frame like Stata's usort
#'
#' Computes the row positions that sort a data frame stably by one or
#' more keys, with the rules of the Stata command \code{usort} 2.0.0:
#' numbers are compared as numbers and text by the ICU collation rules of
#' a locale; missing values (\code{NA}, \code{NaN} and \code{""}) come
#' last, first or among the ordinary values; rows that match words come
#' first or last; a descending key reverses the whole order of that key,
#' missing values and words included; only a subset of rows may be sorted,
#' among its own positions; and rows may be sorted within groups.
#'
#' @param data A data frame (or tibble). Columns may be numeric, integer,
#'   logical, character, factor, \code{Date}, \code{POSIXt} or
#'   \code{difftime}.
#' @param keys Column names, each with an optional attached \code{+}
#'   (ascending, default) or \code{-} (descending): one string such as
#'   \code{"-mpg price"} or a character vector. Wildcards \code{*} and
#'   \code{?} are expanded; repeated columns and \code{by} columns are
#'   skipped; a detached sign (\code{"- mpg"}) is an error.
#' @param by Group columns. The groups are put in ascending order first
#'   (text by code point, as Stata's \code{sort}), and the rows are sorted
#'   within the groups.
#' @param subset A logical vector (one value per row; \code{NA} counts as
#'   \code{FALSE}) or row positions (positions outside the data are
#'   ignored): only these rows are sorted, among their own positions. An
#'   empty subset sorts nothing.
#' @param first,last Words whose rows come first (in the order of the
#'   words) or last (the first word very last). In one string, the words
#'   are separated by blanks, a word with blanks is put in double quotes,
#'   and the string may end in \code{", pos"}, \code{", rpos"} or
#'   \code{", regex"}, as in Stata; a character vector gives one word per
#'   element. Numbers are matched as text (see \code{fmt}) and, with exact
#'   words, as numbers; factors by their labels; a missing value reads
#'   \code{"."} unless \code{ignorem = TRUE}. An empty word matches
#'   nothing.
#' @param first_mode,last_mode \code{"exact"} (default), \code{"pos"}
#'   (substring), \code{"rpos"} (substring searched from the right) or
#'   \code{"regex"} (ICU regular expression).
#' @param ignorecase Match the words regardless of case.
#' @param mfirst,mlast,ignorem Missing values first, last (default) or
#'   sorted as ordinary values (\code{""} before all text, \code{NA} after
#'   all numbers). \code{mfirst} and \code{mlast} may not be combined.
#' @param locale ICU locale, e.g. \code{"cs_CZ"}; default \code{"en_US"}
#'   (the root rules).
#' @param strength,case_first,case_level,normalization,numeric ICU
#'   collator settings, as in Stata's \code{ustrsortkeyex()}:
#'   \code{strength} 1 to 5; \code{case_first} \code{"off"},
#'   \code{"upper"} or \code{"lower"}; the others logical (see
#'   \code{stringi::stri_opts_collator}).
#' @param alternate_shifted,french Logical ICU collator settings.
#' @param fmt \code{sprintf} format of numbers matched as text; default
#'   \code{"\%.15g"} (Stata: \code{\%21.0g}).
#' @param collate A function returning sort keys for a character vector,
#'   used instead of ICU.
#' @return An integer vector \code{p} such that \code{data[p, ]} is sorted.
#'   Invalid calls signal a condition of class \code{usort_error}.
#' @seealso \code{\link{usort}}
#' @examples
#' d <- data.frame(make = c("VW Golf", "Audi", "AMC", NA, "VW Polo"),
#'                 mpg = c(30, 25, 18, 22, 30))
#' usort_order(d, "-mpg make")
#' usort_order(d, "make", first = "VW, pos", mfirst = TRUE)
#' @export
usort_order <- function(data, keys, by = NULL, subset = NULL, first = NULL,
                        last = NULL, first_mode = "exact",
                        last_mode = "exact", ignorecase = FALSE,
                        mfirst = FALSE, mlast = FALSE, ignorem = FALSE,
                        locale = NULL, strength = NULL, case_first = NULL,
                        case_level = NULL, normalization = NULL,
                        numeric = NULL, alternate_shifted = NULL,
                        french = NULL, fmt = "%.15g", collate = NULL) {
    if (!is.data.frame(data)) .usort_stop("data must be a data frame")
    if (isTRUE(mfirst) && isTRUE(mlast))
        .usort_stop("mfirst and mlast may not be combined")
    by <- as.character(by)
    for (b in by) if (!(b %in% names(data)))
        .usort_stop("variable ", b, " not found")
    if (!is.null(strength) && !(strength %in% 1:5))
        .usort_stop("strength must be 1 to 5")
    if (!is.null(case_first) && !(case_first %in% c("off", "upper",
                                                    "lower")))
        .usort_stop("case_first must be 'off', 'upper' or 'lower'")
    if (inherits(try(sprintf(fmt, 1.5), silent = TRUE), "try-error"))
        .usort_stop("invalid format '", fmt, "'")
    spec <- .usort_keys(keys, names(data), by)
    fw <- .usort_words(first, first_mode, "first")
    lw <- .usort_words(last, last_mode, "last")
    oc <- list(locale = if (is.null(locale)) "en_US" else locale)
    if (!is.null(strength)) oc$strength <- as.integer(strength)
    if (!is.null(case_first))
        oc$uppercase_first <- c(off = NA, upper = TRUE,
                                lower = FALSE)[[case_first]]
    for (o in c("case_level", "normalization", "numeric",
                "alternate_shifted", "french"))
        if (!is.null(get(o))) oc[[o]] <- isTRUE(get(o))
    oc <- do.call(stringi::stri_opts_collator, oc)
    n <- nrow(data)
    sel <- rep(TRUE, n)
    if (!is.null(subset)) {
        if (is.logical(subset)) {
            if (length(subset) != n)
                .usort_stop("subset must have one value per row")
            sel <- subset %in% TRUE
        } else {
            sel <- seq_len(n) %in% as.integer(subset)
        }
    }
    bykeys <- function(rows) {           # as Stata's sort: "" first,
        cols <- list()                   # numeric missing last, text in
        for (b in by) {                  # code-point (byte) order
            v <- .usort_column(data[[b]][rows], fmt, oc, identity,
                               need_text = FALSE)
            cl <- rep(4, length(rows))
            cl[v$miss] <- if (v$str) 3 else 5
            cols <- c(cols, list(cl, as.numeric(v$k)))
        }
        cols
    }
    base <- seq_len(n)                   # all rows sorted by `by`
    if (length(by) && n > 1L)
        base <- do.call(order, c(bykeys(base),
                                 list(base, method = "radix")))
    idx <- which(sel[base])              # selected, in that order
    if (length(idx) < 2L) return(base)
    rows <- base[idx]
    m <- length(idx)
    cols <- bykeys(rows)                 # primary key first
    for (i in seq_along(spec$name)) {
        v <- .usort_column(data[[spec$name[i]]][rows], fmt, oc, collate,
                           need_text = length(fw$words) + length(lw$words) > 0)
        cl <- rep(4, m)
        if (isTRUE(mfirst) && !isTRUE(ignorem)) cl[v$miss] <- 0
        else if (isTRUE(ignorem)) cl[v$miss] <- if (v$str) 3 else 5
        else cl[v$miss] <- 8
        r <- numeric(m)
        if (length(fw$words) || length(lw$words)) {
            if (!isTRUE(ignorem))        # as Stata: missing reads "."
                v$text[v$miss] <- "."
            m1 <- if (length(fw$words))
                      .usort_match(v$text, v$nums, fw$words, fw$mode,
                                   ignorecase) else integer(m)
            m2 <- if (length(lw$words))
                      .usort_match(v$text, v$nums, lw$words, lw$mode,
                                   ignorecase) else integer(m)
            m2[m1 > 0L] <- 0L
            cl[m1 > 0L] <- 2
            r[m1 > 0L] <- m1[m1 > 0L]
            cl[m2 > 0L] <- 6
            r[m2 > 0L] <- length(lw$words) - m2[m2 > 0L] + 1
        }
        k <- as.numeric(v$k)
        if (spec$desc[i]) {
            cl <- -cl
            r <- -r
            k <- -k
        }
        cols <- c(cols, list(cl, r, k))
    }
    o <- do.call(order, c(cols, list(seq_len(m), method = "radix")))
    p <- base
    p[idx] <- rows[o]
    p
}

#' Sort a data frame like Stata's usort
#'
#' Stable, locale-aware sorting of a data frame with words that come
#' first or last, placement of missing values and in-place sorting of a
#' subset of rows: the R version of the Stata command \code{usort} 2.0.0
#' (also available as \href{https://github.com/econcz/stata-usort}{usort}
#' for Stata, \href{https://github.com/econcz/pyusort}{pyusort} for Python,
#' \href{https://github.com/econcz/USort.jl}{USort.jl} for Julia and
#' \href{https://github.com/econcz/musort}{musort} for MATLAB/Octave).
#'
#' @param data A data frame (or tibble).
#' @param keys Column names, each with an optional attached \code{+}
#'   (ascending, default) or \code{-} (descending): one string such as
#'   \code{"-mpg price"} or a character vector; \code{*} and \code{?}
#'   wildcards are expanded; duplicates and \code{by} columns are skipped.
#' @param ... Options of \code{\link{usort_order}}: \code{by},
#'   \code{subset}, \code{first}, \code{last}, \code{first_mode},
#'   \code{last_mode}, \code{ignorecase}, \code{mfirst}, \code{mlast},
#'   \code{ignorem}, \code{locale}, the ICU settings, \code{fmt} and
#'   \code{collate}.
#' @return The sorted data frame, with its row names.
#' @seealso \code{\link{usort_order}}
#' @examples
#' cars <- data.frame(
#'     make = c("AMC Concord", "Buick Opel", "Linc. Mark V", "Merc. Bobcat",
#'              "Audi 5000", "VW Diesel", "VW Rabbit"),
#'     mpg = c(22, 26, 12, 22, 17, 41, 25),
#'     price = c(4099, 4453, 13594, 3829, 9690, 5397, 4697),
#'     rep78 = c(3, NA, 3, 4, 5, 5, 4),
#'     foreign = factor(rep(c("Domestic", "Foreign"), c(4, 3))))
#' usort(cars, "rep78", mfirst = TRUE)              # missing values first
#' usort(cars, "-mpg -price")                       # descending keys
#' usort(cars, "-mpg", subset = cars$foreign == "Domestic")
#' usort(cars, "make", by = "foreign", first = "VW, pos")
#' usort(cars, "rep78", first = "3", last = "5")
#' usort(cars, "make", first = "^(linc|merc), regex", ignorecase = TRUE)
#' w <- data.frame(w = c("Zebra", "čaj", "Hrad", "Chata", "Cesta"))
#' usort(w, "w", locale = "cs_CZ")                  # Czech rules
#' @export
usort <- function(data, keys, ...) {
    data[usort_order(data, keys, ...), , drop = FALSE]
}
