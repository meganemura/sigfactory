# frozen_string_literal: true

# A recipe of a deploy tool that the Steepfile has checked. The tool runs it
# in a process with none of the app, so what it runs by a name replaces
# nothing here.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"test\", \"lib\"\nend\n",
    "app/models/sent_crate.rb" => "class SentCrate\n  def title = \"a\"\n  def marked = mark(\"b\")\n\n  private\n\n  def mark(word) = word.upcase\nend\n",
    "Capfile" => "require \"capistrano/setup\"\n",
    "lib/capistrano/sync.rb" => "namespace :sync do\n  def synced(which) = send(which, self)\n  task(:pull) { YAML.load(ERB.new(capture(\"cat shared\")).result) }\nend\n"
  }
}.freeze
CASES = [
  ["a result beside a recipe that runs a template", nil, "\"a\"", "SentCrate#title"],
  ["a parameter beside a recipe that runs a template", nil, "\"b\"", "SentCrate#mark(word)"]
].freeze
