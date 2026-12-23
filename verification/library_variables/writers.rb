# frozen_string_literal: true

# The writes of a library's variable that take the shipped types of its
# readers away (Workspace#written_variables).
#
# First a booted shop says which classes and modules stand above an object
# that a reader reads: a write in the body of any of them lands there. Then
# each of these is opened in a text of its own that writes the variables, and
# the rule is asked which it counts. A few of them are opened, included into,
# and written on in the other ways that Ruby has, in FORMS.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby writers.rb APP
require "fileutils"
require "open3"

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
names = File.join(app, "app/models/opened_names.rb")
shift = File.join(app, "app/models/shift.rb")
GEMFILE = { "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "BUNDLER_VERSION" => nil }.freeze

# A reader's class, by the variable. A class's own object ends in `::<<self`.
READERS = [["@inbound_email", "ActionMailbox::Base"], ["@_message", "ActionMailer::Base"], ["@_message", "ActionMailer::MessageDelivery"], ["@_request", "ActionController::Metal"],
           ["@_request", "ActionView::Helpers::ControllerHelper"], ["@_response", "ActionController::Metal"], ["@headers", "ActionDispatch::Response"], ["@tag_builder", "ActionView::Helpers::TagHelper"],
           ["@errors", "ActiveModel::Validations"], ["@zone_default", "Time::<<self"], ["@application", "Rails::<<self"], ["@config", "Rails::Application"]].freeze

unless ENV["INSIDE"]
  raise "#{app} is there" if File.exist?(app)

  system("cp", "-a", ENV.fetch("SHOP"), app) or raise
  File.write(File.join(app, "go.rb"), <<~RUBY)
    Rails.application.eager_load!
    name = ->(one) { Module.instance_method(:name).bind_call(one) }
    all = ObjectSpace.each_object(Module).to_a
    top = all.select { |one| (called = name.(one)) && called.match?(/\\A[A-Z][\\w:]*\\z/) && !called.include?("Generated") && (Object.const_get(called).equal?(one) rescue false) }
    #{READERS.inspect}.each do |variable, reader|
      held = Object.const_get(reader.delete_suffix("::<<self")) rescue next
      held = held.singleton_class if (own = reader.end_with?("::<<self"))
      below = own ? [held] : all.grep(Class).select { _1 <= held }
      above = below.flat_map(&:ancestors).uniq
      top.each do |one|
        kind = one.is_a?(Class) ? "class" : "module"
        puts "LANDS \#{variable} \#{kind} \#{name.(one)} def" if above.include?(one)
        puts "LANDS \#{variable} \#{kind} \#{name.(one)} def self." if own && held <= one.singleton_class
      end
    end
  RUBY
  lands = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "go.rb", chdir: app).first.scan(/^LANDS (.*)$/).flatten.uniq
  FileUtils.rm_f(File.join(app, "go.rb"))
  File.write(File.join(app, "tmp/lands.txt"), lands.join("\n"))
  # The facts hold a library's class that a text of the app opens.
  File.write(names, "class OpenedNames\nend\n#{lands.map { _1.split(" ")[1, 2] }.uniq.reject { |_, name| name == "BasicObject" }.map { |kind, name| "#{kind} ::#{name}\nend\n" }.join}")
  puts Open3.capture2e(GEMFILE, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app).first.lines.last
  exec({ "INSIDE" => "1", **GEMFILE }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", File.expand_path(__FILE__), app)
end

require "sigfactory/cli"
facts = Sigfactory::Facts.load(File.join(app, Sigfactory::Workspace::FACTS))
project = Dir.chdir(app) { Sigfactory::Project.open(app) }
declared = Sigfactory::Declarations.read(app, project.libraries(Sigfactory::CLI::SIGNATURE), cache: File.join(app, Sigfactory::Workspace::CACHE))
counted = lambda do |text|
  File.write(shift, "class Shift\nend\n#{text}\n")
  raise text unless Prism.parse(File.read(shift)).success?

  Sigfactory::Workspace.new(app).send(:written_variables, ["app/models/shift.rb"], facts, declared).keys
end

lands = File.readlines(File.join(app, "tmp/lands.txt"), chomp: true).map { _1.split(" ", 4) }
missed = lands.group_by { |_, *place| place }.flat_map do |(kind, name, by), rows|
  found = counted.("#{kind} ::#{name}\n  #{by}#{" " unless by.end_with?(".")}shift(v) = #{READERS.map(&:first).uniq.join(" = ")} = v\nend")
  rows.map(&:first).uniq.reject { found.include?(_1) }.map { "#{_1} in #{kind} #{name}, #{by}" }
end
puts "#{lands.size} writes in a class or module above a reader, not counted: #{missed.size}", missed

W = "@errors = @_request = @zone_default = @application = v"
D = "def shift(v) = #{W}".freeze
FORMS = {
  "plain" => "K X\n  #{D}\nend", "nested name" => "module OddIn\n  K ::X\n    #{D}\n  end\nend", "class_eval" => "X.class_eval do\n  #{D}\nend", "class_exec" => "X.class_exec(1) do |_|\n  #{D}\nend",
  "send class_eval" => "X.send(:class_eval) do\n  #{D}\nend", "define_method" => "X.define_method(:shift) { |v| #{W} }", "define_method, own" => "K X\n  define_method(:shift) { |v| #{W} }\nend",
  "include" => "module OddM\n  #{D}\nend\nX.include(OddM)", "prepend" => "module OddM\n  #{D}\nend\nX.prepend(OddM)", "send include" => "module OddM\n  #{D}\nend\nX.send(:include, OddM)", "include in the body" => "module OddM\n  #{D}\nend\nK X\n  include OddM\nend",
  "include a new module" => "X.include(Module.new { #{D} })", "a module in a constant" => "OddM = Module.new do\n  #{D}\nend\nX.include(OddM)", "included hook" => "module OddM\n  def self.included(one) = one.class_eval { #{D} }\nend\nX.include(OddM)",
  "concern" => "module OddM\n  extend ActiveSupport::Concern\n  included do\n    #{D}\n  end\nend\nX.include(OddM)", "by a list" => "[X].each { |one| one.class_eval { #{D} } }", "by a local" => "one = X\none.class_eval do\n  #{D}\nend",
  "by another name" => "OddOther = X\nK OddOther\n  #{D}\nend", "by another name in a module" => "module OddIn\n  Other = ::X\n  K Other\n    #{D}\n  end\nend", "by const_get" => "Object.const_get(:X).class_eval do\n  #{D}\nend", "a text" => "X.class_eval <<~R\n  #{D}\nR", "instance_variable_set" => "K X\n  def shift(v) = %i[@errors @_request @zone_default @application].each { |name| instance_variable_set(name, v) }\nend",
  "ivar set, spelled" => "K X\n  def shift(v)\n    instance_variable_set(:@errors, v)\n    instance_variable_set(:@_request, v)\n    instance_variable_set(:@zone_default, v)\n    instance_variable_set(\"@application\", v)\n  end\nend",
  "or write" => "K X\n  def shift(v)\n    @errors ||= v\n    @_request &&= v\n    @zone_default ||= v\n    @application += v\n  end\nend", "multiple write" => "K X\n  def shift(v)\n    @errors, @_request, (@zone_default, *@application) = v\n  end\nend",
  "a rescue" => "K X\n  def shift(v)\n    raise v\n  rescue => @errors\n    begin; raise v; rescue => @_request; end\n    begin; raise v; rescue => @zone_default; end\n    begin; raise v; rescue => @application; end\n  end\nend",
  "a for" => "K X\n  def shift(v)\n    for @errors in v do end\n    for @_request in v do end\n    for @zone_default in v do end\n    for @application in v do end\n  end\nend", "in a block" => "K X\n  def shift(v)\n    [1].each { #{W} }\n  end\nend",
  "attr_writer" => "K X\n  attr_writer :errors, :_request, :zone_default, :application\nend", "attr_accessor by a call" => "X.attr_accessor(:errors, :_request, :zone_default, :application)",
  "refined" => "module OddR\n  refine X do\n    #{D}\n  end\nend", "of a class below" => "class OddBelow < X\nend\nZzBelow.superclass.class_eval do\n  #{D}\nend", "instance_method moved" => "module OddM\n  #{D}\nend\nX.define_method(:shift, OddM.instance_method(:shift))",
  "class << self" => "class << X\n  #{D}\nend", "BEGIN block" => "if true\n  K X\n    #{D}\n  end\nend", "in a def" => "class OddMaker\n  def self.go = X.class_eval { #{D} }\nend", "a proc" => "GIVE = proc { #{D} }\nX.class_eval(&GIVE)", "tap" => "X.tap { |one| one.class_eval { #{D} } }", "with" => "X.then { _1.class_eval { #{D} } }",
}.freeze
ALL = %w[@errors @_request @zone_default @application].freeze
LANDS = { "Object" => ALL, "BasicObject" => ALL, "Kernel" => ALL, "Module" => %w[@zone_default @application], "Class" => %w[@zone_default], "ActiveRecord::Base" => %w[@errors], "ActionController::Metal" => %w[@_request], "Order" => %w[@errors] }.freeze
LANDS.each do |name, wanted|
  missed = FORMS.filter_map do |form, text|
    next if form == "of a class below" && %w[Kernel Class Module BasicObject].include?(name)
    # The class object of a model or a controller is no reader here.
    next if form == "class << self" && !%w[Object Kernel].include?(name)

    lost = wanted - counted.(text.gsub(/\bK (?=[:A-Z])/, name == "Kernel" ? "module " : "class ").gsub(/\bX\b/, name))
    "#{form}: #{lost.join(" ")}" unless lost.empty?
  end
  puts "#{name}: #{FORMS.size} ways to write, not counted: #{missed.size}", missed
end
