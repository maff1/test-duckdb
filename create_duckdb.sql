
-- Build DuckDB database from CSVs
-- Run with: duckdb -init create_duckdb.sql toydb.duckdb
CREATE OR REPLACE TABLE samples AS SELECT * FROM read_csv_auto('/home/marco/Documents/uosa/cultura/test-duckdb/data/samples.csv', DATEFORMAT='%Y-%m-%d');
CREATE OR REPLACE TABLE demographics AS SELECT * FROM read_csv_auto('/home/marco/Documents/uosa/cultura/test-duckdb/data/demographics.csv');
CREATE OR REPLACE TABLE gene AS SELECT * FROM read_csv_auto('/home/marco/Documents/uosa/cultura/test-duckdb/data/gene.csv');
CREATE INDEX IF NOT EXISTS idx_samples_sample_id ON samples(sample_id);
CREATE INDEX IF NOT EXISTS idx_samples_patient_id ON samples(patient_id);
CREATE INDEX IF NOT EXISTS idx_demo_patient_id ON demographics(patient_id);
CREATE INDEX IF NOT EXISTS idx_gene_sample_id ON gene(sample_id);
