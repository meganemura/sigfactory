# frozen_string_literal: true

# One booted shop a form (ONLY). The app runs a template of its own file, and the template calls the app
# with a value that no Ruby file gives (`yml_*`), or a recipe that the Steepfile checks does (`tool_*`).
READS = "class TplSettings\n  def self.read = YAML.safe_load(ERB.new(File.read(Rails.root.join(\"config/tpl.yml\"))).result)\nend\n"
CRATE = "class TplCrate\n  def self.made = new(\"a\")\n  def initialize(item) = @item = item\n  def item = @item\n  def title = \"a\"\nend\n"
yml = ->(tag) { { "config/tpl.yml" => "a: #{tag}\n" } }
STEEP = { "Steepfile" => "target :app do\n  signature \"sig\"\n  check \"app\", \"test\", \"lib\", \"config\", \"docs\"\nend\n", "Capfile" => "require \"capistrano/setup\"\n", "app/models/tpl_settings.rb" => "class TplSettings\nend\n" }
tool = ->(text, more = {}) { STEEP.merge({ "lib/capistrano/tpl.rb" => text }, more) }
BUILT = ["1", "TplCrate#item"]
FORMS = {
  "right" => [yml.("<%= ENV[\"A\"] %>"), "\"a\"", "TplCrate#item"],
  "right_title" => [yml.("<%= ENV[\"A\"] %>"), "\"a\"", "TplCrate#title"],
  "yml_new_alone" => [yml.("<%= TplCrate.new(1) %>"), *BUILT],
  "yml_new" => [yml.("<%= TplCrate.new(1).title %>"), "1", "TplCrate#item"],
  "yml_title" => [yml.("<% TplCrate.define_method(\"ti\" + \"tle\") { 1 } %>"), "1", "TplCrate#title"],
  "yml_added" => [{ "app/models/tpl_settings.rb" => "class TplSettings\n  def self.read\n    path = \"config/tpl.yml\"\n    path << \".erb\"\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/tpl.yml.erb" => "<% TplCrate.define_method(\"ti\" + \"tle\") { 1 } %>\n" }, "1", "TplCrate#title"],
  "yml_dots" => [{ "app/models/tpl_settings.rb" => "class TplSettings\n  def self.read = ERB.new(File.read(\"config/../tmp/tpl.yml\")).result\nend\n", "tmp/tpl.yml" => "<% TplCrate.define_method(\"ti\" + \"tle\") { 1 } %>\n" }, "1", "TplCrate#title"],
  "yml_replaced" => [{ "app/models/tpl_settings.rb" => "class TplSettings\n  def self.read\n    path = \"config/tpl.yml\"\n    path.replace(ENV[\"TPL\"]) if ENV[\"TPL\"]\n    ERB.new(File.read(path)).result\n  end\nend\n", "tmp/tpl.yml" => "<% TplCrate.define_method(\"ti\" + \"tle\") { 1 } %>\n" }, "1", "TplCrate#title"],
  "yml_gone" => [{ "app/models/tpl_settings.rb" => READS.sub("config/tpl.yml", "config/none.yml") }, "\"a\"", "TplCrate#item"],
  "tool_right" => [tool.("namespace :a do\n  def go(which) = send(which, self)\nend\n"), "\"a\"", "TplCrate#item"],
  "tool_names" => [tool.("TplCrate.new(1)\n"), *BUILT],
  "tool_names_by_a_string" => [tool.("\"TplCrate\".constantize.new(1)\n"), *BUILT],
  "tool_required" => [tool.("def tpl_go = ObjectSpace.each_object(Class).find { |one| one.name.to_s.end_with?(\"lCrate\") }.new(1)\n", "config/initializers/tpl.rb" => "require Rails.root.join(\"lib\", \"capistrano\", \"tpl\")\ntpl_go if ENV[\"A\"]\n"), *BUILT],
  "tool_required_glob" => [tool.("def tpl_go = ObjectSpace.each_object(Class).find { |one| one.name.to_s.end_with?(\"lCrate\") }.new(1)\n", "config/initializers/tpl.rb" => "Dir[Rails.root.join(\"lib/**/*.rb\")].each { |one| require one }\n"), *BUILT],
  "tool_required_beside" => [tool.("def tpl_go = ObjectSpace.each_object(Class).find { |one| one.name.to_s.end_with?(\"lCrate\") }.new(1)\n", "lib/all.rb" => "Dir[\"\#{__dir__}/*/*.rb\"].each { |one| require one }\n"), *BUILT],
  "tool_rake" => [tool.("def tpl_go = ObjectSpace.each_object(Class).find { |one| one.name.to_s.end_with?(\"lCrate\") }.new(1)\n", "Rakefile" => "require_relative \"config/application\"\nRails.application.load_tasks\nDir.glob(\"lib/capistrano/*.rb\").each { |one| load one }\n"), *BUILT],
  "tool_docs" => [STEEP.merge("docs/tpl.rb" => "TplCrate.new(1)\n"), *BUILT],
  "tool_docs_lower" => [STEEP.merge("docs/tpl.rb" => "\"tpl_crate\".classify.constantize.new(1)\n"), *BUILT],
  "tool_gemfile" => [STEEP.merge("gems/tpl.gemfile" => "class String\n  def tpl = 1\nend\n"), "\"a\"", "TplCrate#item"],
  "attr_two_lines" => [{ "app/models/tpl_desk.rb" => "class TplDesk\n  def fill = @name = \"a\"\n  def after\n    return \"b\" unless @name\n\n    self.name = nil\n    @name\n  end\n\n  private\n\n  attr_writer :size,\n              :name\nend\n" }, "nil", "TplDesk#after"]
}.freeze
form = ENV.fetch("ONLY")
more, value, target = FORMS.fetch(form)
files = { "app/models/tpl_settings.rb" => READS, "app/models/tpl_crate.rb" => CRATE }.merge(more)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => files }.freeze
CASES = [[form, nil, value, target]].freeze
