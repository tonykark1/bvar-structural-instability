download_checked <- function(url, dest) {
  if (!file.exists(dest)) {
    temp <- paste0(dest, ".tmp")
    download.file(url, temp, mode = "wb", quiet = FALSE)
    stopifnot(file.info(temp)$size > 100)
    stopifnot(file.rename(temp, dest))
  }
  data.frame(file = dest, url = url, bytes = file.info(dest)$size,
    sha256 = sha_file(dest), fetched_utc = format(Sys.time(), tz = "UTC", usetz = TRUE))
}
fetch_data <- function() {
  base <- "https://www.stlouisfed.org/-/media/project/frbstl/stlouisfed/research/fred-md"
  a <- download_checked(paste0(base, "/historical-vintages-of-fred-md-2015-01-to-2025-12.zip"), "data/raw/fred-md-2015-2025.zip")
  b <- download_checked(paste0(base, "/monthly/2026-10-md.csv"), "data/raw/2026-10.csv")
  if (!dir.exists("data/raw/vintages")) unzip(a$file, exdir = "data/raw/vintages")
  csv_write(rbind(a, b), "data/source-manifest.csv")
}
read_vintage <- function(path, variables) {
  x <- read.csv(path, check.names = FALSE, stringsAsFactors = FALSE)
  names(x)[1] <- "date"
  stopifnot(all(variables %in% names(x)))
  dates <- as.Date(x$date, "%m/%d/%Y")
  valid <- !is.na(dates)
  out <- data.frame(date = dates[valid], x[valid, variables, drop = FALSE])
  out[variables] <- lapply(out[variables], as.numeric)
  out <- out[order(out$date), ]
  stopifnot(!anyDuplicated(out$date))
  out
}
transform_vintage <- function(raw, config) {
  stopifnot(all(raw$INDPRO[is.finite(raw$INDPRO)] > 0), all(raw$CPIAUCSL[is.finite(raw$CPIAUCSL)] > 0))
  y <- raw
  for (v in c("INDPRO", "CPIAUCSL")) y[[v]] <- c(NA_real_, 100 * diff(log(raw[[v]])))
  for (v in c("UNRATE", "FEDFUNDS", "GS10")) y[[v]] <- c(NA_real_, diff(raw[[v]]))
  y[y$date >= as.Date(config$sample_start), ]
}
vintage_catalog <- function() {
  paths <- list.files("data/raw/vintages", "\\.csv$", full.names = TRUE, recursive = TRUE, ignore.case = TRUE)
  get_tag <- function(p) {
    b <- basename(p)
    tag <- regmatches(b, regexpr("20[0-9]{2}[-m][0-9]{1,2}", b))
    if (!length(tag)) return(NA_character_)
    s <- strsplit(tag, "[-m]")[[1]]
    sprintf("%s-%02d", s[1], as.integer(s[2]))
  }
  tags <- vapply(paths, get_tag, "")
  good <- !is.na(tags)
  out <- data.frame(vintage = tags[good], path = paths[good])
  out <- rbind(out, data.frame(vintage = "2026-10", path = "data/raw/2026-10.csv"))
  out <- out[order(out$vintage), ]
  stopifnot(!anyDuplicated(out$vintage))
  out
}
information_set <- function(raw, config) {
  y <- transform_vintage(raw, config)
  good <- complete.cases(y[, config$variables])
  stopifnot(any(good))
  first <- which(good)[1]; last <- tail(which(good), 1)
  stopifnot(all(good[first:last])) # never silently bridge interior missing observations
  y <- y[first:last, ]
  stopifnot(nrow(y) >= config$min_history, all(diff(as.integer(format(y$date, "%Y")) * 12 + as.integer(format(y$date, "%m"))) == 1))
  y
}
prepare_data <- function(config) {
  catalog <- vintage_catalog()
  vintages <- setNames(lapply(catalog$path, read_vintage, variables = config$variables), catalog$vintage)
  audit <- do.call(rbind, lapply(names(vintages), function(v) {
    r <- vintages[[v]]; z <- transform_vintage(r, config); z <- z[complete.cases(z), ]
    data.frame(vintage = v, first_complete = min(z$date), last_complete = max(z$date), n = nrow(z),
      missing_cells = sum(is.na(r[, config$variables])), raw_sha256 = sha_file(catalog$path[catalog$vintage == v]))
  }))
  csv_write(audit, "data/vintage-audit.csv")
  saveRDS(vintages, "data/processed/vintages-selected-series.rds")
  csv_write(vintages[["2026-10"]], "data/processed/final-levels.csv")
  csv_write(transform_vintage(vintages[["2026-10"]], config), "data/processed/final-transformed.csv")
  vintages
}
target_value <- function(vintages, origin_vintage, target_date, config, definition = "final") {
  candidates <- if (definition == "final") config$evaluation_vintage else names(vintages)[names(vintages) > origin_vintage]
  for (v in candidates) {
    z <- transform_vintage(vintages[[v]], config)
    j <- match(target_date, z$date)
    if (!is.na(j) && all(is.finite(as.numeric(z[j, config$variables]))))
      return(list(y = as.numeric(z[j, config$variables]), vintage = v))
  }
  list(y = rep(NA_real_, length(config$variables)), vintage = NA_character_)
}
