// The root module is here for go-lib calls that test this repository itself (canary.yml): their jobs
// set up Go from a target's root go.mod. Every other module here is its own.
module example.com/ci-canary

go 1.24
