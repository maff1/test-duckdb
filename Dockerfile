# Dockerfile for running a single Shiny app directly (no Shiny Server)
FROM rocker/r-ver:4.4.1

# System dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    libssl-dev libcurl4-openssl-dev libxml2-dev \
    && rm -rf /var/lib/apt/lists/*

# R packages needed
RUN R -e "install.packages(c('shiny','DBI','duckdb','dplyr','dbplyr','ggplot2','DT','readr'))"

# App directory
WORKDIR /app

# Copy Shiny app and DuckDB (baked-in DB)
COPY app.R /app/app.R
COPY toydb.duckdb /app/toydb.duckdb

# Expose Shiny app port
EXPOSE 3838

# Run the app directly
CMD ["R", "-e", "shiny::runApp('/app', port=3838, host='0.0.0.0')"]
