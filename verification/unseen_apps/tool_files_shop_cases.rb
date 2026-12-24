# frozen_string_literal: true

# A file that ToolFiles leaves out, where the booted app or one of its processes runs it all the
# same.
# `Pack#packmark(given)` and `Pack#packset=(given)` get "a" there and 1 in the file. In the form of bin/probe, one form a shop:
# ONLY names it.
PACK = "class Pack\n  attr_accessor :packword\n  def self.kept = new.tap { |pack| pack.packword = \"a\" }.tap { |pack| pack.packmark(\"a\") }.tap { |pack| pack.packset = \"a\" }\n  def packmark(given) = given.to_s\n  def packset=(given)\n    given.to_s\n  end\nend\n"
CODE = "Pack.new.tap { |pack| pack.packword = 1 }.tap { |pack| pack.packmark(1) }"
LATE = "class LatePack\n  def self.go = #{CODE}\nend\n".freeze
SHOP_ROOT = File.expand_path("test/fixture/shop", defined?(ProbeTool) ? ProbeTool::ROOT : ".")
gemfile = File.read(File.join(SHOP_ROOT, "Gemfile"))
lock = File.read(File.join(SHOP_ROOT, "Gemfile.lock"))
before = "    overrides = "
app = "config/application.rb"
FORMS = {
  "code_only" => { "write" => { "docs/late/first.rb" => "#{CODE}\n" } },
  "shell_def" => { "write" => { "lib/tasks/late.rake" => "task(:examples) { sh \"for f in docs/late/*.rb; do bin/rails runner $f; done\" }\n", "docs/late/first.rb" => "def go\n  #{CODE}\nend\n\ngo\n" } },
  "right_none" => { "write" => { "docs/late/first.rb" => "puts 1\n" } },
  "shell_word" => { "write" => { "lib/tasks/late.rake" => "task(:examples) { sh \"for f in docs/late/*.rb; do bin/rails runner $f; done\" }\n", "docs/late/first.rb" => "def go\n  :pack.to_s.classify.constantize.new.tap { |pack| pack.packmark(1) }\nend\n\ngo\n" } },
  "shell_class" => { "write" => { "lib/tasks/late.rake" => "task(:examples) { sh \"for f in docs/late/*.rb; do bin/rails runner $f; done\" }\n", "docs/late/late_pack.rb" => "#{LATE}LatePack.go\n" } },
  "right" => { "write" => { "docs/late/late_pack.rb" => LATE } },
  "vendored" => { "write" => {
    "Gemfile" => "#{gemfile}gem \"late_pack\", path: \"vendor/late_pack\"\n",
    "Gemfile.lock" => "PATH\n  remote: vendor/late_pack\n  specs:\n    late_pack (1.0.0)\n\n#{lock.sub("  rails (=", "  late_pack!\n  rails (=").sub(/^CHECKSUMS\n(  action_text.*?)(?=  loofah)/m) { "#{$&}  late_pack (1.0.0)\n" }}",
    "vendor/late_pack/late_pack.gemspec" => "Gem::Specification.new { |spec| spec.name = \"late_pack\"; spec.version = \"1.0.0\"; spec.summary = \"Late\"; spec.authors = [\"Shop\"]; spec.files = [\"lib/late_pack.rb\"] }\n",
    "vendor/late_pack/lib/late_pack.rb" => LATE
  } },
  "autoloaded" => { "write" => { "docs/late/late_pack.rb" => LATE }, "insert" => [[app, before, "    config.autoload_paths << \"\#{root}/docs/late\"\n"]] },
  "pushed" => { "write" => { "docs/late/late_pack.rb" => LATE, "config/initializers/late.rb" => "Zeitwerk::Loader.new.tap { |loader| loader.push_dir(Rails.root.join(\"docs/late\").to_s) }.setup\n" } },
  "initializers" => { "write" => { "docs/late/late_pack.rb" => LATE }, "insert" => [[app, before, "    config.paths[\"config/initializers\"] << \"docs/late\"\n"]] },
  "lazily" => { "write" => { "docs/late/late_pack.rb" => LATE, "config/initializers/late.rb" => "autoload :LatePack, File.join(__dir__, \"..\", \"..\", \"docs\", \"late\", \"late_pack\")\n" } },
  "dependency" => { "write" => { "docs/late/late_pack.rb" => LATE, "config/initializers/late.rb" => "require_dependency Rails.root.join(\"docs\", \"late\", \"late_pack\").to_s\n" } },
  "rake" => { "write" => { "docs/late/late.rake" => "task(late: :environment) { #{CODE} }\n" }, "insert" => [["Rakefile", "Rails.application.load_tasks", "Rake.add_rakelib \"docs/late\"\n"]] },
  "viewed" => { "write" => { "docs/late/show.html.erb" => "<% #{CODE} %>\n", "app/controllers/late_controller.rb" => "class LateController < ActionController::Base\n  prepend_view_path Rails.root.join(\"docs\")\n  def show = render(template: \"late/show\")\nend\n" } },
  "view_path" => { "write" => { "docs/late/show.html.erb" => "<% #{CODE} %>\n", "app/controllers/late_controller.rb" => "class LateController < ActionController::Base\n  def show = render(template: \"late/show\")\nend\n" }, "insert" => [[app, before, "    config.paths[\"app/views\"] << \"docs\"\n"]] },
  "view_app" => { "write" => { "app/views/late/show.html.erb" => "<% #{CODE} %>\n", "app/controllers/late_controller.rb" => "class LateController < ActionController::Base\n  def show = render(template: \"late/show\")\nend\n" } },
  "view_lib" => { "write" => { "lib/pages/late/show.html.erb" => "<% #{CODE} %>\n", "app/controllers/late_controller.rb" => "class LateController < ActionController::Base\n  def show = render(template: \"late/show\")\nend\n" }, "insert" => [[app, before, "    config.paths[\"app/views\"] << \"lib/pages\"\n"]] },
  "rendered" => { "write" => { "docs/late/show.html.erb" => "<% #{CODE} %>\n", "app/controllers/late_controller.rb" => "class LateController < ActionController::Base\n  def show = render(file: Rails.root.join(\"docs\", \"late\", \"show.html.erb\").to_s)\nend\n" } },
  "erb" => { "write" => { "docs/late/show.html.erb" => "<% #{CODE} %>\n", "app/models/late_text.rb" => "class LateText\n  def show = ERB.new(Rails.root.join(\"docs\", \"late\", \"show.html.erb\").read).result\nend\n" } },
  "settings" => { "write" => { "script/reset" => "#!/usr/bin/env ruby\n# Run with bin/rails runner\nPack.latest.packset = Pack.count\n", "app/models/pack.rb" => PACK.sub("attr_accessor :packword", "attr_accessor :packword\n  def self.latest = @latest ||= new\n  def self.count = 1") } },
  "jbuilder" => { "write" => { "app/views/packs/show.html.ruby" => "@pack.packset = @pack.class.name.size\n" } },
  "thor" => { "write" => { "lib/started.rb" => "require_relative \"../config/environment\"\n", "Thorfile" => "require \"./lib/started\"\n#{CODE}\n" } },
  "runner" => { "write" => { "bin/examples" => "#!/bin/sh\nfor f in docs/late/*.rb; do bin/rails runner \"$f\"; done\n", "docs/late/first.rb" => "#{CODE}\n" } },
  "shell_line" => { "write" => { "lib/tasks/late.rake" => "task(:examples) { sh \"for f in docs/late/*.rb; do bin/rails runner $f; done\" }\n", "docs/late/first.rb" => "#{CODE}\n" } },
  "lib_folders" => { "write" => { "lib/capistrano/late_pack.rb" => LATE }, "insert" => [[app, before, "    config.autoload_paths += Dir[\"\#{config.root}/lib/**/\"]\n"]] },
  "goes_into" => { "write" => { "bin/examples" => "#!/bin/sh\ncd docs\nfor f in late/*.rb; do ../bin/rails runner \"$f\"; done\n", "docs/late/first.rb" => "#{CODE}\n" } },
  "goes_def" => { "write" => { "bin/examples" => "#!/bin/sh\ncd docs\nfor f in late/*.rb; do ../bin/rails runner \"$f\"; done\n", "docs/late/first.rb" => "def go\n  #{CODE}\nend\n\ngo\n" } },
  "workflow" => { "write" => { ".github/workflows/ci.yml" => "jobs:\n  examples:\n    steps:\n      - run: bin/rails runner docs/late/first.rb\n", "docs/late/first.rb" => "#{CODE}\n" } },
  "root_file" => { "write" => { "bin/resets" => "#!/bin/sh\nbin/rails runner cleanup\n", "cleanup" => "#{CODE}\n" } },
  "root_def" => { "write" => { "bin/resets" => "#!/bin/sh\nbin/rails runner cleanup\n", "cleanup" => "def go\n  #{CODE}\nend\n\ngo\n" } },
  "named" => { "write" => { "config/initializers/late.rb" => "Dir[Rails.root.join(\"lib/ext/*.rb\")].each { require _1 }\nload ENV[\"LATE\"] if ENV[\"LATE\"]\n", "docs/late/late_pack.rb" => LATE } }
}.freeze
only = ENV.fetch("ONLY", "right")
spec = FORMS.fetch(only)
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => { "app/models/pack.rb" => PACK }.merge(spec["write"]), "insert" => spec["insert"] || [] }.freeze
value = only == "right_none" ? "\"a\"" : "1"
CASES = [[only, nil, value, %w[settings jbuilder].include?(only) ? "Pack#packset=(given)" : "Pack#packmark(given)"]].freeze
