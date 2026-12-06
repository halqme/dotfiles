-- Rex configuration. Each module under collab/ adds its own actions and keys.
-- The Toggle actions close what they opened when pressed again.

require("collab.worktree") -- Open Worktree…            alt+cmd+w
require("collab.review") --   Toggle Review Layout       alt+cmd+r
require("collab.agent") --    Message Agent…             alt+cmd+m
--                            Send Output to Agent…      alt+cmd+o
require("collab.github") --   Toggle PR Checks           alt+cmd+c
--                            Toggle Issue               alt+cmd+i
require("collab.dev") --      Toggle Dev Server          alt+cmd+d
--                            Toggle Browser             alt+cmd+b
