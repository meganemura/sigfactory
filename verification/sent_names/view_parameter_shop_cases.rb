# A private method of a helper that a partial calls with another value. The
# partial is rendered by a name no text gives, so its Ruby is not read, and
# the calls the texts show are not all there are.
SHOP = {
  "write" => {
    "app/helpers/shown_helper.rb" => "module ShownHelper\n  def head = shown(\"a\")\n\n  private\n\n  def shown(value) = value\nend\n",
    "app/views/loose/_shown.html.erb" => "<%= shown(count) %>\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["a private helper method an unread partial calls", nil, "1", "ShownHelper#shown"],
  ["the public one that calls it", nil, "\"a\"", "ShownHelper#head"]
].freeze
