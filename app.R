
# app.R - Shiny app to query DuckDB, plot, and export data
# Packages
library(shiny)
library(DBI)
library(duckdb)
library(dplyr)
library(dbplyr)
library(ggplot2)
library(DT)
library(readr)

# Connect to DuckDB (read-only)
db_path <- "toydb.duckdb"
con <- dbConnect(duckdb::duckdb(), dbdir = db_path, read_only = TRUE)

onStop(function() {
  try(dbDisconnect(con, shutdown = TRUE), silent = TRUE)
})

# Table references
samples_tbl <- tbl(con, "samples")
demo_tbl    <- tbl(con, "demographics")
gene_tbl    <- tbl(con, "gene")

# Preload choices
tissue_levels <- samples_tbl %>% distinct(tissue_type) %>% collect() %>% pull(tissue_type)
condition_levels <- samples_tbl %>% distinct(`condition`) %>% collect() %>% pull(`condition`)
sex_levels <- demo_tbl %>% distinct(sex) %>% collect() %>% pull(sex)
gene_levels <- gene_tbl %>% distinct(gene_id) %>% collect() %>% pull(gene_id)
age_range <- demo_tbl %>% summarise(min_age = min(age), max_age = max(age)) %>% collect()

ui <- fluidPage(
  titlePanel("Toy Omics Explorer (DuckDB + Shiny)"),
  sidebarLayout(
    sidebarPanel(
      h4("Filters"),
      selectInput("tissue", "Tissue type:", choices = c("All", tissue_levels), selected = "All", multiple = TRUE),
      selectInput("condition", "Condition:", choices = c("All", condition_levels), selected = condition_levels, multiple = TRUE),
      selectInput("sex", "Sex:", choices = c("All", sex_levels), selected = sex_levels, multiple = TRUE),
      sliderInput("age", "Age range:", min = age_range$min_age, max = age_range$max_age, value = c(age_range$min_age, age_range$max_age)),
      selectizeInput("genes", "Genes:", choices = gene_levels, selected = head(gene_levels, 3), multiple = TRUE, options = list(maxItems = 5)),
      actionButton("run", "Run query"),
      hr(),
      downloadButton("download_csv", "Export results (CSV)")
    ),
    mainPanel(
      tabsetPanel(
        tabPanel("Results", DTOutput("results")),
        tabPanel("Plot",
                 selectInput("plot_type", "Plot type:", choices = c("Box: expression ~ tissue", "Box: expression ~ condition", "Scatter: expression vs age"), selected = "Box: expression ~ tissue"),
                 plotOutput("plot", height = "480px")
        ),
        tabPanel("SQL",
                 helpText("Advanced: run custom SQL. Result limited to 10,000 rows."),
                 textAreaInput("sql", "SQL:", rows = 8,
"SELECT g.sample_id, g.gene_id, g.expression, s.tissue_type, s.condition, d.age, d.sex
FROM gene g
JOIN samples s ON g.sample_id = s.sample_id
JOIN demographics d ON s.patient_id = d.patient_id
WHERE g.gene_id IN ('GENE001','GENE002')
LIMIT 100;"),
                 actionButton("run_sql", "Run SQL"),
                 DTOutput("sql_results")
        )
      )
    )
  )
)

server <- function(input, output, session) {

  # Reactive query based on UI filters
  build_query <- reactive({
    req(input$genes)
    s <- samples_tbl
    d <- demo_tbl
    g <- gene_tbl %>% filter(gene_id %in% input$genes)

    joined <- g %>%
      inner_join(s, by = c("sample_id" = "sample_id")) %>%
      inner_join(d, by = c("patient_id" = "patient_id"))

    if (!is.null(input$tissue) && !("All" %in% input$tissue)) {
      joined <- joined %>% filter(tissue_type %in% !!input$tissue)
    }
    if (!is.null(input$condition) && !("All" %in% input$condition)) {
      joined <- joined %>% filter(`condition` %in% !!input$condition)
    }
    if (!is.null(input$sex) && !("All" %in% input$sex)) {
      joined <- joined %>% filter(sex %in% !!input$sex)
    }
    joined <- joined %>% filter(age >= !!input$age[1], age <= !!input$age[2])

    joined %>% select(sample_id, gene_id, expression, tissue_type, `condition`, age, sex, bmi, ethnicity, collection_date)
  })

  results_df <- eventReactive(input$run, {
    build_query() %>% collect()
  }, ignoreInit = TRUE)

  output$results <- renderDT({
    dat <- results_df()
    if (is.null(dat)) return(NULL)
    datatable(dat, extensions = "Buttons", options = list(scrollX = TRUE, pageLength = 15))
  })

  output$download_csv <- downloadHandler(
    filename = function() {
      paste0("query_results_", Sys.Date(), ".csv")
    },
    content = function(file) {
      dat <- results_df()
      validate(need(!is.null(dat) && nrow(dat) > 0, "No data to export. Click 'Run query' first."))
      readr::write_csv(dat, file)
    }
  )

  # Plot
  output$plot <- renderPlot({
    dat <- results_df()
    req(dat, nrow(dat) > 0)

    if (input$plot_type == "Box: expression ~ tissue") {
      ggplot(dat, aes(x = tissue_type, y = expression)) +
        geom_boxplot() +
        facet_wrap(~ gene_id, scales = "free_y") +
        xlab("Tissue") + ylab("Expression")
    } else if (input$plot_type == "Box: expression ~ condition") {
      ggplot(dat, aes(x = `condition`, y = expression)) +
        geom_boxplot() +
        facet_wrap(~ gene_id, scales = "free_y") +
        xlab("Condition") + ylab("Expression")
    } else {
      ggplot(dat, aes(x = age, y = expression)) +
        geom_point(alpha = 0.6) +
        facet_wrap(~ gene_id, scales = "free_y") +
        xlab("Age") + ylab("Expression")
    }
  })

  # SQL runner
  sql_results_df <- eventReactive(input$run_sql, {
    req(input$sql)
    q <- paste(input$sql, "LIMIT 10000")
    tryCatch({
      DBI::dbGetQuery(con, q)
    }, error = function(e) {
      data.frame(error = toString(e))
    })
  }, ignoreInit = TRUE)

  output$sql_results <- renderDT({
    dat <- sql_results_df()
    if (is.null(dat)) return(NULL)
    datatable(dat, extensions = "Buttons", options = list(scrollX = TRUE, pageLength = 10))
  })
}

shinyApp(ui, server)
