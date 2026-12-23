--!nonstrict
-- The list of jobs. To add one: write lib/jobs/<name>.luau (see README.md for
-- the fields a job has) and require it here.
return {
    require("jobs/trucking"),
    require("jobs/taxi"),
}
