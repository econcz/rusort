test_that("numbers sort as numbers, missing last", {
    d <- data.frame(x = c(-5, -10, 3, -0.5, NA, 100, 1e20, -100.25, 2, 9e19))
    expect_equal(usort(d, "x")$x, c(-100.25, -10, -5, -0.5, 2, 3, 100, 9e19,
                                    1e20, NA))
    expect_equal(usort(d, "-x")$x[1:3], c(NA, 1e20, 9e19))
    expect_true(is.na(usort(d, "x", mfirst = TRUE)$x[1]))
    expect_true(is.na(usort(d, "-x", mfirst = TRUE)$x[10]))
})

test_that("ties are stable and keys combine", {
    d <- data.frame(g = (0:299) %% 3, id = 0:299)
    s <- usort(d, "g")
    for (g in 0:2) expect_false(is.unsorted(s$id[s$g == g]))
    s <- usort(d, "-g")
    expect_equal(s$g[1], 2)
    expect_false(is.unsorted(s$id[s$g == 2]))
    d <- data.frame(a = c(1, 1, 2, 2), b = c(1, 2, 1, 2))
    expect_equal(usort_order(d, "-a b"), c(3L, 4L, 1L, 2L))
    expect_equal(usort_order(d, c("a", "-b")), c(2L, 1L, 4L, 3L))
})

test_that("strings follow the locale", {
    w <- c("Zebra", "čaj", "Hrad", "Ångström", "Chata",
           "Cesta", "")
    d <- data.frame(s = w)
    expect_equal(usort(d, "s")$s, w[c(4, 2, 6, 5, 3, 1, 7)])
    expect_equal(usort(d, "-s")$s[1:2], c("", "Zebra"))
    expect_equal(usort(d[-7, , drop = FALSE], "s", locale = "cs_CZ")$s,
                 w[c(4, 6, 2, 3, 5, 1)])
    expect_equal(usort(data.frame(s = c("b", "a", "C")), "s",
                       collate = function(x) x)$s, sort(c("b", "a", "C"),
                                                        method = "radix"))
})

test_that("words come first or last", {
    d <- data.frame(make = c("VW Rabbit", "Audi 5000", "AMC Pacer",
                             "VW Dasher", "Lincoln Mark", "Buick Opel",
                             "Mercury Zephyr", NA))
    s <- usort(d, "make", first = "VW, pos")$make
    expect_equal(s[1:2], c("VW Dasher", "VW Rabbit"))
    expect_true(is.na(s[8]))
    s <- usort(d, "make", last = c("Audi 5000", "AMC Pacer"))$make
    expect_equal(s[6:8], c("AMC Pacer", "Audi 5000", NA))
    s <- usort(d, "make", first = "^(merc|linc), regex",
               ignorecase = TRUE)$make
    expect_equal(s[1:2], c("Lincoln Mark", "Mercury Zephyr"))
    s <- usort(d, "-make", first = "VW, pos")$make
    expect_true(is.na(s[1]))
    expect_equal(s[7:8], c("VW Rabbit", "VW Dasher"))
    d <- data.frame(x = c(1, 2, 3, NA, 4))
    expect_equal(usort(d, "x", first = 3, last = 1)$x, c(3, 2, 4, 1, NA))
    f <- data.frame(r = factor(c("two", "one", "three", NA, "one"),
                               levels = c("one", "two", "three")))
    expect_equal(as.character(usort(f, "r", first = "three")$r[1:3]),
                 c("three", "one", "one"))
    expect_error(usort(d, "x", first = "(, regex"), class = "usort_error")
})

test_that("subset and by", {
    d <- data.frame(x = c(5, 4, 3, 2, 1, 0))
    expect_equal(usort(d, "x", subset = d$x %in% c(5, 3, 1))$x,
                 c(1, 4, 3, 2, 5, 0))
    expect_equal(usort(d, "x", subset = 1:3)$x, c(3, 4, 5, 2, 1, 0))
    d <- data.frame(g = c(2, 1, 2, 1), x = c(1, 2, 3, 4))
    s <- usort(d, "-x", by = "g")
    expect_equal(paste(s$g, s$x), c("1 4", "1 2", "2 3", "2 1"))
    expect_equal(usort(d, "g x", by = "g")$x, c(2, 4, 1, 3))
})

test_that("errors and edge cases", {
    d <- data.frame(x = c(2, 1))
    expect_error(usort(d, "x", mfirst = TRUE, mlast = TRUE),
                 class = "usort_error")
    expect_error(usort(d, "x", strength = 9), class = "usort_error")
    expect_error(usort(d, "x", first = "a", first_mode = "fuzzy"),
                 class = "usort_error")
    for (k in c("- x", "nosuch", "+"))
        expect_error(usort(d, k), class = "usort_error")
    d <- data.frame(f1 = c(2, 1, 1), f2 = c(0, 1, 0))
    expect_equal(usort_order(d, "f*"), c(3L, 2L, 1L))
    expect_equal(nrow(usort(d[0, ], "f1")), 0L)
    expect_equal(usort_order(d[1, ], "f1"), 1L)
})
