-- Renders Markdown headings, lists, tables and code blocks in the buffer.
-- Options: plugin_options.render_markdown (passed as is).
return {
	"MeanderingProgrammer/render-markdown.nvim",
	enabled = require("mivn.settings").plugin_enabled("render_markdown"),
	ft = { "markdown" },
	opts = require("mivn.settings").plugin_options("render_markdown"),
}
