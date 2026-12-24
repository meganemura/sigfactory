# frozen_string_literal: true

# Asks the two pure readers of rule 7 on texts. A line says `plain` where the reader takes the template or
# the load for one that defines nothing. Run from a checkout: `bundle exec ruby -Ilib files_and_loads.rb`.
require "sigfactory"
require "sigfactory/names/file_templates"
require "sigfactory/names/own_loads"

SHOP = "class Shop\n  def read = YAML.safe_load(ERB.new(File.read(\"config/shop.yml\")).result)\nend\n"
tag = ->(code) { { "app/shop.rb" => SHOP, "config/shop.yml" => "a: #{code}\n" } }
read = ->(path) { { "app/shop.rb" => SHOP.sub("\"config/shop.yml\"", path) } }
{
  "right" => tag.("<%= ENV[\"A\"] %>"),
  "a method of the app" => tag.("<%= Crate.reset(:title) %>"),
  "a def" => tag.("<% def title = 1 %>"),
  "a def on a class" => tag.("<% def Crate.title = 1 %>"),
  "a push" => tag.("<% Crate::WORDS << 1 %>"),
  "a push by a call" => tag.("<% Crate::WORDS.push(1) %>"),
  "a clear" => tag.("<% Crate::WORDS.clear %>"),
  "a replace" => tag.("<% Crate::WORDS.first.replace(\"b\") %>"),
  "Marshal" => tag.("<%= Marshal.load(ENV[\"A\"]) %>"),
  "a class made" => tag.("<%= Class.new(Crate) { attr_writer :a } %>"),
  "a Struct" => tag.("<%= Struct.new(:title) %>"),
  "a refinement of a name" => tag.("<%= Crate.public_method(:title) %>"),
  "a stub" => tag.("<% allow(Crate).to receive(:title) %>"),
  "class_eval of a text" => tag.("<% Crate.class_eval(ENV[\"A\"]) %>"),
  "a tag in a string" => tag.("<%= \"<% def title = 1 %%>\" %>"),
  "a tag over two lines" => tag.("<%\n def title = 1\n%>"),
  "a constant" => tag.("<% Crate::WORD = 1 %>"),
  "a mode of lines" => { "app/shop.rb" => SHOP.sub("yml\"))", "yml\"), trim_mode: \"%\")"), "config/shop.yml" => "% def title = 1\na: 1\n" },
  "a mode in a local" => { "app/shop.rb" => SHOP.sub("yml\"))", "yml\"), trim_mode: MODE)"), "config/shop.yml" => "% def title = 1\na: 1\n" },
  "a file that is not there" => read.("\"config/none.yml\""),
  "a template that is not there" => read.("\"config/none.erb\""),
  "a file that the app writes" => read.("\"tmp/shop.yml\""),
  "a file that the app writes, by dots" => read.("\"config/../tmp/shop.yml\""),
  "a file that the app writes, by the root and dots" => read.("Rails.root.join(\"config\", \"..\", \"tmp\", \"shop.yml\")"),
  "a file that the app writes, by the root" => read.("Rails.root.join(\"tmp/shop.yml\")"),
  "a file above the app" => read.("\"config/../../shop.yml\""),
  "a path in a parameter" => { "app/shop.rb" => "class Shop\n  def read(path) = ERB.new(File.read(path)).result\nend\n" },
  "a constant of two classes" => { "app/shop.rb" => "class Shop\n  PATH = \"config/shop.yml\"\n  def read = ERB.new(File.read(PATH)).result\nend\n", "app/a.rb" => "class Tin\n  PATH = \"a\"\nend\n" },
  "a constant of a gem" => { "app/shop.rb" => "class Shop < Gem::Thing\n  def read = ERB.new(File.read(PATH)).result\nend\n", "app/a.rb" => "class Tin\n  PATH = \"config/shop.yml\"\nend\n" },
  "a path added to" => tag.("<% def title = 1 %>").merge("app/shop.rb" => "class Shop\n  def read\n    path = +\"config/plain\"\n    path << \".erb\"\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/plain" => "a", "config/plain.erb" => "<% def title = 1 %>"),
  "a path added to by a call" => { "app/shop.rb" => "class Shop\n  def read\n    path = String.new(\"config/plain.yml\")\n    path.concat(\".erb\")\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/plain.yml.erb" => "<% def title = 1 %>" },
  "a literal path added to" => { "app/shop.rb" => "class Shop\n  def read\n    path = \"config/plain.yml\"\n    path << \".erb\"\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/plain.yml.erb" => "<% def title = 1 %>" },
  "a path changed in place" => { "app/shop.rb" => "class Shop\n  def read\n    path = \"config/plain.yml\"\n    path.sub!(\"plain\", \"other\")\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/other.yml" => "<% def title = 1 %>" },
  "a constant path added to" => { "app/shop.rb" => "class Shop\n  PATH = \"config/plain.yml\"\n  PATH << \".erb\"\n  def read = ERB.new(File.read(PATH)).result\nend\n", "config/plain.yml.erb" => "<% def title = 1 %>" },
  "a path chosen" => { "app/shop.rb" => "class Shop\n  def read(way)\n    path = if way then \"config/a.yml\" else \"config/b.yml\" end\n    ERB.new(File.read(path)).result\n  end\nend\n", "config/b.yml" => "<% def title = 1 %>" },
  "a path chosen by one end" => { "app/shop.rb" => "class Shop\n  def read(way)\n    path = if way then \"config/a.yml\" end\n    ERB.new(File.read(path || ENV[\"A\"])).result\n  end\nend\n" },
  "a second template" => tag.("<%= ERB.new(File.read(\"config/b.yml\")).result(binding) %>").merge("config/b.yml" => "<%= ENV[\"A\"] %>"),
  "a second template that defines" => tag.("<%= ERB.new(File.read(\"config/b.yml\")).result(binding) %>").merge("config/b.yml" => "<% def title = 1 %>"),
  "a second template by a local of two values" => tag.("<% path = \"config/b.yml\" %><% path = \"config/c.yml\" %><%= ERB.new(File.read(path)).result %>").merge("config/b.yml" => "1", "config/c.yml" => "<% def title = 1 %>"),
  "a second template by a local added to" => tag.("<% path = \"config/b.yml\" %><% path << \".erb\" %><%= ERB.new(File.read(path)).result %>").merge("config/b.yml" => "1", "config/b.yml.erb" => "<% def title = 1 %>"),
  "a second template beside" => tag.("<%= ERB.new(File.read(File.join(__dir__, \"b.yml\"))).result %>").merge("config/b.yml" => "<% def title = 1 %>"),
  "a second template beside, from the root" => tag.("<%= ERB.new(File.read(File.join(__dir__, \"b.yml\"))).result %>").merge("b.yml" => "<% def title = 1 %>", "config/b.yml" => "1"),
  "the file of a gem" => tag.("<%= ERB.new(File.read(File.join(Gem::Specification.find_by_name(\"extras\").gem_dir, \"b.yml\"))).result %>").merge("gems/extras/extras.gemspec" => "Gem::Specification.new { }", "gems/extras/b.yml" => "<% def title = 1 %>"),
  "an ERB of its own" => tag.("<%= 1 %>").merge("app/erb.rb" => "class Shop\n  class ERB\n    def initialize(a) = Object.class_eval(a)\n  end\nend\n")
}.each do |name, texts|
  out = Sigfactory::FileTemplates.new(texts).plain(texts)
  puts "#{out.equal?(texts) ? "held " : "plain"}  template: #{name}"
end

{
  "right" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\nend\n",
  "none" => "class Import\n  def run(path) = load(path)\nend\n",
  "a class above of the same last name" => "class Import < ActiveRecord::Base\n  def run(path) = load(path)\nend\nmodule Shop\n  class Base\n    def load(path) = 1\n  end\nend\n",
  "a class above" => "class Import < Base\n  def run(path) = load(path)\nend\nclass Base\n  def load(path) = 1\nend\n",
  "a class of the same name in a module" => "class Import\n  def run(path) = load(path)\nend\nmodule Shop\n  class Import\n    def load(path) = 1\n  end\nend\n",
  "super" => "class Import\n  def run(path) = load(path)\n  def load(path) = super\nend\n",
  "super by its method" => "class Import\n  def run(path) = load(path)\n  def load(path) = method(__method__).super_method.call(path)\nend\n",
  "Kernel in its def" => "class Import\n  def run(path) = load(path)\n  def load(path) = Kernel.load(path)\nend\n",
  "undefined" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\n  undef load\nend\n",
  "undefined below" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\nend\nclass Low < Import\n  undef_method \"load\"\nend\n",
  "undefined by a list" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\n  remove_method(*%i[load])\nend\n",
  "undefined by a send" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\nend\nImport.send(:remove_method, :load)\n",
  "undefined by a computed list" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\nend\nImport.instance_methods(false).grep(/lo/).each { |name| Import.send(:remove_method, name) }\n",
  "aliased below" => "class Import\n  def run(path) = load(path)\n  def load(path) = 1\nend\nclass Low < Import\n  alias load require_it\n  def require_it(path) = Kernel.load(path)\nend\n",
  "before its def runs" => "class Import\n  def self.run(path) = load(path)\n  run(\"a\")\n  def self.load(path) = 1\nend\n",
  "a def under a condition" => "class Import\n  def run(path) = load(path)\n  if ENV[\"A\"]\n    def load(path) = 1\n  end\nend\n",
  "in class << self" => "class Import\n  class << self\n    def run(path) = load(path)\n  end\n  def load(path) = 1\nend\n",
  "a block on another object" => "class Import\n  def run(path) = Tin.go { load(path) }\n  def load(path) = 1\nend\n",
  "an iterator of the app's own" => "class Import\n  def run(path) = Tin.new.each { load(path) }\n  def load(path) = 1\nend\nclass Tin\n  def each(&) = Object.new.instance_exec(&)\nend\n"
}.each do |name, text|
  found = Sigfactory::OwnLoads.new([Prism.parse(text).value]).calls
  puts "#{found.empty? ? "held " : "plain"}  load: #{name}"
end
