# frozen_string_literal: true

# What a controller test puts into the segment of a path, and the type that
# sigfactory writes for `@code = params[:key]`. Each form has a controller, a
# key, and a test of its own in one booted copy of the shop. Rails runs the
# tests first and says what each action read. "WRONG" is a String declared
# where the test gave another value.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby run.rb CHECKOUT FOLDER [NAMES]
#
# FOLDER is new.
checkout, dir, *only = ARGV
$LOAD_PATH.unshift("#{checkout}/lib", "#{checkout}/test")
require "sigfactory"
require "fileutils"
require "open3"
require "minitest"
Minitest.singleton_class.define_method(:autorun) {}
require "test_helper"

# Name => [the value for the key, what the app holds beside it]
FORMS = {
  "literal" => ["\"a\"", {}],
  "column" => ["Order.create!(customer: buyer).status", {}],
  "column_of_local" => ["buyer.name", {}],
  "listed" => ["[buyer.name]", {}],
  # A column has the name of a method of the library, and the test calls that.
  "mail_to" => ["Mail.new(to: \"a@example.com\").to", {}],
  "mail_cc" => ["Mail.new(cc: \"a@example.com\").cc", {}],
  "hash_values" => ["{ a: \"b\" }.values", {}],
  "file_lines" => ["\"a\\nb\".lines", {}],
  "relation_name" => ["buyer.kind", { "app/models/kinds.rb" => "module Kinds\n  def self.included(base) = base.column_names.each { |name| base.define_method(name) { [super()] } if name == \"kind\" }\nend\n",
                                       "config/initializers/kinds.rb" => "Rails.application.config.to_prepare { Customer.include(Module.new { def kind = super }); Customer.prepend(Kinds) }\n" }]
}.freeze
COLUMNS = %w[to cc values lines kind].freeze

forms = only.empty? ? FORMS : FORMS.slice(*only)
abort "#{dir} is there already" if File.exist?(dir)
FileUtils.mkdir_p(dir)
Shop.copy(dir, database: true)
write = lambda do |path, text|
  FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
  File.write(File.join(dir, path), text)
end
File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\nSigfactory.check_tests = true\n", mode: "a")
app = File.read(File.join(dir, "config/application.rb"))
write.("config/application.rb", app.sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"\nrequire \"mail\""))
schema = File.read(File.join(dir, "db/schema.rb"))
write.("db/schema.rb", schema.sub('t.string "invite_token"') { "#{_1}\n#{COLUMNS.map { |name| "    t.string \"#{name}\"" }.join("\n")}" })
write.("config/routes.rb", "Rails.application.routes.draw do\n#{forms.keys.map { "  resources :#{_1}_parts, only: :show, param: :k_#{_1}\n" }.join}end\n")
forms.each do |name, (value, files)|
  camel = name.split("_").map(&:capitalize).join
  files.each { |path, text| write.(path, text) }
  write.("app/controllers/#{name}_parts_controller.rb", "class #{camel}PartsController < ActionController::Base\n  def show\n    @code = params[:k_#{name}]\n    head :ok\n  end\nend\n")
  write.("test/controllers/#{name}_parts_controller_test.rb", <<~RUBY)
    class #{camel}PartsControllerTest < ActionController::TestCase
      def test_show
        buyer = Customer.create!(name: "Ada", email: "ada@example.com", kind: "new")
        get :show, params: { k_#{name}: #{value} }
      end
    end
  RUBY
end
write.("tell.rb", <<~RUBY)
  ActiveRecord::Schema.verbose = false
  load "db/schema.rb"
  require "active_support/testing/autorun"
  require "action_controller/test_case"
  class ActionController::TestCase
    setup { @routes = Rails.application.routes }
    teardown { puts "RAN \#{@controller.class.controller_path.delete_suffix("_parts")} \#{@controller.instance_variable_get(:@code).inspect}" }
  end
  Dir["test/controllers/*_test.rb"].each { |file| load file }
RUBY
env = { "BUNDLE_GEMFILE" => File.join(dir, "Gemfile"), "RUBYOPT" => nil, "RUBYLIB" => nil }
load_schema = "ActiveRecord::Schema.verbose = false; load 'db/schema.rb'"
_, err, = Bundler.with_unbundled_env { Open3.capture3({ "BUNDLE_GEMFILE" => File.join(dir, "Gemfile") }, "ruby", "bin/rails", "runner", load_schema, chdir: dir) }
warn err unless err.empty?
said, err, = Bundler.with_unbundled_env { Open3.capture3(env.compact, "ruby", "bin/rails", "runner", "tell.rb", chdir: dir) }
File.delete(File.join(dir, "tell.rb"))
ran = said.scan(/RAN (\S+) (.*)$/).to_h
warn said, err if ran.size < forms.size
status, out, err = Shop.sigfactory(dir, "rbs")
warn out, err unless status == 0
forms.each_key do |name|
  type = File.read(File.join(dir, "sig/sigfactory/#{name}_parts_controller.rbs"))[/^\s*@code: (.*)$/, 1] || "untyped"
  right = type == "untyped" || ran[name].to_s.start_with?("\"")
  puts "#{right ? "ok   " : "WRONG"} #{name}: #{type} (gave #{ran[name] || "nothing"})"
end
