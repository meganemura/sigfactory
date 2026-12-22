# frozen_string_literal: true

# What the built rule on ActiveModel::Attributes writes for a form in an app,
# beside what the reader gives there. Each case becomes files in a copy of
# the app, which `sigfactory rbs` reads and Rails then runs. Cases on a
# model ask the same of a column, where the types are on by default.
#
#   ruby verification/attribute_values/built_ways.rb APP WORK [NAMES]
#
# APP is an app with its bundle and its database, as a copy of the shop
# fixture, and WORK an empty folder for the copies. SIGFACTORY names the
# checkout to run (this one by default), and NAMES is a pattern. It prints
# HOLE where the type does not hold the value, HOLDS where it does, UNTYPED,
# and FINDING where `sigfactory check` refuses a line of ordinary code.
require "fileutils"
require "open3"

INTEGER = "attribute :quantity, :integer"
# A method of the app that gives the object to read. The boot loads its file
# and does not run it.
RUN = ->(code) { { "app/models/changer.rb" => "class Changer\n  def self.run\n    form = OrderForm.new\n    #{code.gsub("\n", "\n    ")}\n    form\n  end\nend\n" } }
# The same with an object of the app's own class Box as the value.
BOX = ->(body) { { "app/models/box.rb" => "class Box\n  #{body.gsub("\n", "\n  ")}\nend\n" }.merge(RUN["form = OrderForm.new(quantity: Box.new)"]) }
LOUD = { "app/models/loud.rb" => "module Loud\n  def quantity = \"\#{super} pieces\"\nend\n" }.freeze
LOUD_PERCENT = { "app/models/loud.rb" => "module Loud\n  def percent = \"\#{super}%\"\nend\n" }.freeze
COUPON = ->(code) { { "app/models/changer.rb" => "class Changer\n  def self.run\n    form = Coupon.new(percent: 3)\n    #{code}\n    form\n  end\nend\n" } }

# name => [the body of OrderForm, the files beside it]
CONVERSIONS = {
  "an end that is a call" => [INTEGER, BOX["def to_i = \"raw\".freeze"]],
  "an end that is a method of the class" => [INTEGER, BOX["def to_i = code\ndef code = \"raw\""]],
  "an end that is a variable" => [INTEGER, BOX["def initialize = @code = \"raw\"\ndef to_i = @code"]],
  "an end that is a local" => [INTEGER, BOX["def to_i\n  code = \"raw\"\n  code\nend"]],
  "an end that is a constant" => [INTEGER, BOX["CODE = \"raw\"\ndef to_i = CODE"]],
  "a rescue at the end" => [INTEGER, BOX["def to_i = Integer(\"x\") rescue \"none\""]],
  "a product of numbers" => [INTEGER, BOX["def to_i = 3 * 1.5"]],
  "a quotient" => [INTEGER, BOX["def to_i = 7.fdiv(2)"]],
  "a text by to_s" => [INTEGER, BOX["def to_i = code.to_s\ndef code = 3"]],
  "a to_s that gives a number" => ["attribute :quantity, :string", BOX["def to_s = code\ndef code = 3"]],
  "send(:define_method)" => [INTEGER, BOX["send(:define_method, :to_i) { \"raw\" }"]],
  "send(:attr_accessor)" => [INTEGER, BOX["send(:attr_accessor, :to_i)\ndef initialize = self.to_i = \"raw\""]],
  "the alias of def_delegator" => [INTEGER, BOX["extend Forwardable\ndef_delegator :@code, :upcase, :to_i\ndef initialize = @code = \"raw\""]],
  "delegate_missing_to" => [INTEGER, BOX["Row = Struct.new(:id) { def to_i = id }\ndelegate_missing_to :@row\ndef initialize = @row = Row.new(\"raw\")"]],
  "method_missing that reads a hash" => [INTEGER, BOX["def initialize = @all = Hash.new(\"raw\")\ndef method_missing(name, *) = @all[name]"]],
  "method_missing that gives a text of the name" => [INTEGER, BOX["def method_missing(name, *) = \"\#{name}?\".upcase"]],
  "method_missing that gives an object" => [INTEGER, BOX["def method_missing(name, ...) = Box.new"]],
  "method_missing by define_method" => [INTEGER, BOX["define_method(:method_missing) { |name, *| \"raw\" }"]],
  "a default of such a class" => ["Late = Class.new { def to_i = code; def code = \"raw\" }\n  attribute :quantity, :integer, default: -> { Late.new }", RUN[""]],
  "Array#to_i of the app's own" => [INTEGER, { "config/initializers/array.rb" => "class Array\n  def to_i = map(&:to_i)\nend\n" }.merge(RUN["form.quantity = [\"1\", \"2\"]"])]
}.freeze
READERS = {
  "form.extend(Loud)" => [INTEGER, LOUD.merge(RUN["form.extend(Loud)"])],
  "OrderForm.include(Loud)" => [INTEGER, LOUD.merge(RUN["OrderForm.include(Loud)"])],
  "OrderForm.prepend(Loud)" => [INTEGER, LOUD.merge(RUN["OrderForm.prepend(Loud)"])],
  "form.singleton_class.include(Loud)" => [INTEGER, LOUD.merge(RUN["form.singleton_class.include(Loud)"])],
  "class_eval of a file's text" => [INTEGER, { "config/order_form.fields" => "attribute :quantity, :string\n" }.merge(RUN["OrderForm.class_eval(File.read(Rails.root.join(\"config/order_form.fields\")))\nform = OrderForm.new(quantity: \"raw\")"])],
  "instance_eval of a file's text" => [INTEGER, { "config/order_form.fields" => "attribute :quantity, :string\n" }.merge(RUN["OrderForm.instance_eval(Rails.root.join(\"config/order_form.fields\").read)\nform = OrderForm.new(quantity: \"raw\")"])],
  "a scale of 0.5" => ["attribute :quantity, :decimal, scale: 0.5", RUN["form.quantity = \"3.7\""]]
}.freeze
# Ordinary code beside a form. The type stays, and no line is refused.
ORDINARY = {
  "a writer that cleans a text" => ["#{INTEGER}\n  def quantity=(value)\n    super(value.to_s.delete(\",\"))\n  end", RUN["form.quantity = \"1,000\""]],
  "a writer that takes a hash" => ["#{INTEGER}\n  def quantity=(value)\n    super(value.is_a?(Hash) ? value.fetch(:amount) : value)\n  end", RUN["form.quantity = { amount: 3 }"]],
  "a writer that takes a list" => ["#{INTEGER}\n  def quantity=(values)\n    super(values.sum)\n  end", RUN["form.quantity = [1, 2]"]],
  "whole numbers" => [INTEGER, RUN["form.quantity = 3\nform.quantity = 1.5\nform.quantity = \"3\"\nform.quantity = 1r\nform.quantity = nil\nform.quantity = false\nform.quantity = Time.current\nform.quantity = 1.day"]],
  "decimals" => ["attribute :quantity, :decimal", RUN["form.quantity = 3\nform.quantity = 1.5\nform.quantity = \"3\"\nform.quantity = 1r\nform.quantity = nil\nform.quantity = true\nform.quantity = BigDecimal(\"1\")"]],
  "floats" => ["attribute :quantity, :float", RUN["form.quantity = 3\nform.quantity = \"3\"\nform.quantity = nil\nform.quantity = Time.current\nform.quantity = 1.day\nform.quantity = BigDecimal(\"1\")"]],
  "texts" => ["attribute :quantity, :string", RUN["form.quantity = 3\nform.quantity = :three\nform.quantity = nil\nform.quantity = Date.current\nform.quantity = \"a\""]],
  "a price with to_d" => ["attribute :quantity, :decimal", { "app/models/price.rb" => "class Price\n  def to_d = BigDecimal(\"3\")\nend\n" }.merge(RUN["form.quantity = Price.new"])],
  "a column's value" => [INTEGER, RUN["form.quantity = Coupon.first&.id\nform.quantity = Coupon.count"]],
  "a read after a test" => [INTEGER, RUN["if form.quantity\n  form.quantity + 1\nend\nreturn form unless form.quantity\nform.quantity * 2"]]
}.freeze
MODELS = {
  "model: coupon.extend(Loud)" => LOUD_PERCENT.merge(COUPON["form.extend(Loud)"]),
  "model: Coupon.include(Loud)" => LOUD_PERCENT.merge(COUPON["Coupon.include(Loud)"]),
  "model: Coupon.prepend(Loud)" => LOUD_PERCENT.merge(COUPON["Coupon.prepend(Loud)"]),
  "model: coupon.singleton_class.include(Loud)" => LOUD_PERCENT.merge(COUPON["form.singleton_class.include(Loud)"]),
  "model: define_method by a name from data" => COUPON["Coupon.define_method(ENV.fetch(\"READER\", \"percent\")) { \"many\" }"],
  "model: class_eval of a file's text" => { "config/coupon.readers" => "def percent = \"many\"\n" }.merge(COUPON["Coupon.class_eval(File.read(Rails.root.join(\"config/coupon.readers\")))"])
}.freeze

# The classes that each written type holds, beside nil.
HOLDS = { "::Integer" => %w[Integer], "::Float" => %w[Float], "::BigDecimal" => %w[BigDecimal], "::String" => %w[String] }.freeze

app, work, names = ARGV
abort "usage: ruby #{$PROGRAM_NAME} APP WORK [NAMES]" unless app && work
checkout = File.expand_path(ENV.fetch("SIGFACTORY", File.join(__dir__, "../..")))
tool = { "BUNDLE_GEMFILE" => File.join(checkout, "Gemfile"), "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp") }
form = ->(body) { { "app/forms/order_form.rb" => "class OrderForm\n  include ActiveModel::Model\n  include ActiveModel::Attributes\n\n  #{body}\nend\n" } }
rows = CONVERSIONS.merge(READERS, ORDINARY).to_h { |name, (body, files)| [name, [form[body].merge(files), "order_form", "quantity"]] }
rows.merge!(MODELS.transform_values { [_1, "coupon", "percent"] })
queue = Queue.new
rows.each { |name, row| queue << [name, *row] if names.nil? || name.match?(Regexp.new(names)) }
queue.close

Array.new(3) do |index|
  Thread.new do
    dir = File.join(File.expand_path(work), "app#{index}")
    while (name, files, signature, reader = queue.pop)
      FileUtils.rm_rf(dir)
      FileUtils.cp_r("#{File.expand_path(app)}/.", dir, preserve: true)
      # The signatures of the copy are of another run, so a run that fails must not read them.
      FileUtils.rm_rf(File.join(dir, "sig/sigfactory"))
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.active_model_type_attributes = true if Sigfactory.respond_to?(:active_model_type_attributes=)\n", mode: "a")
      files.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), text) }
      sigfactory = ->(*args) { Open3.capture2e(tool, "bundle", "exec", "ruby", "-I#{checkout}/lib", "#{checkout}/exe/sigfactory", *args, chdir: dir).first }
      log = sigfactory.("rbs")
      written = File.join(dir, "sig/sigfactory/#{signature}.rbs")
      line = File.exist?(written) ? File.read(written)[/def #{reader}: .*/] : nil
      type = line && line[/-> (\S+)\s*\z/, 1]
      code = "value = Changer.run.#{reader}; puts \"VALUE \#{value.class}\""
      value = Open3.capture2e({ "BUNDLE_GEMFILE" => nil }, "bin/rails", "runner", code, chdir: dir).first
      given = value[/^VALUE (\S+)/, 1]
      findings = ORDINARY.key?(name) ? sigfactory.("check", *files.keys.grep(/\Aapp/)).lines.grep(/\Aapp.*:\d+/) : []
      verdict = if type.nil? || given.nil? then "ERROR"
                elsif type == "untyped" then "UNTYPED"
                elsif given == "NilClass" ? type.end_with?("?") : HOLDS.fetch(type.delete_suffix("?")).include?(given) then "HOLDS"
                else "HOLE"
                end
      verdict = "FINDING" if verdict == "HOLDS" && findings.any?
      puts "#{verdict.ljust(8)}#{name}: #{type || log.lines.last} #{given || value.lines.first} #{findings.first}".strip
    end
  end
end.each(&:join)
