# Executive summary

Run: full_13f8af14f25e

Some convergence or precision checks failed. Comparisons involving the affected models are descriptive. See the model-specific hypothesis decisions.



|model | standardized_crps|
|:-----|-----------------:|
|M0    |            0.8844|
|M1    |            0.8675|
|M2    |            0.7190|
|M3    |            0.7288|
|M4    |            0.7190|



|hypothesis |model |benchmark |   n| difference| percent_change|  ci_low| ci_high| p_boot| p_holm|
|:----------|:-----|:---------|---:|----------:|--------------:|-------:|-------:|------:|------:|
|H1         |M2    |M1        | 120|    -0.1486|       -17.1254| -0.3401| -0.0329|  0.056|  0.168|
|H2_rolling |M3    |M2        | 120|     0.0099|         1.3715| -0.0076|  0.0289|  0.287|  0.574|
|H2_break   |M4    |M2        | 120|     0.0000|         0.0000|  0.0000|  0.0000|  1.000|  1.000|



|hypothesis |assessment   |reason                                                                                             |
|:----------|:------------|:--------------------------------------------------------------------------------------------------|
|H1         |Inconclusive |A relevant SV convergence or independent-seed precision check failed.                              |
|H2         |Inconclusive |A relevant convergence or independent-seed precision check failed. M4 always used the M2 fallback. |
|H3         |Inconclusive |A relevant convergence or independent-seed precision check failed.                                 |
|H4         |Inconclusive |A relevant convergence or independent-seed precision check failed.                                 |

Break-adaptive windows: 0/120. Full evaluation runtime: 19.67 minutes. See paper, diagnostics and limitations before using the findings.
