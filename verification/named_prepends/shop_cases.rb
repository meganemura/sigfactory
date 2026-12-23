# frozen_string_literal: true

# A module of the app that code after the boot puts into a class or an object
# the text does not name, asked where the def that it stands ahead of is an
# inherited one, a column's reader, or a library's method. For bin/probe, with
# inference on; GROUP=late, sides, rows, or evals picks the texts, since one
# module of unknown names takes the types of all. ONLY=include runs one row.
TRACKING = File.read(File.join(ENV.fetch("SIGFACTORY"), "test/fixture/shop/vendor/tracking/tracking.rb")).lines.grep_v(/on_load\(:action_mailer\)/).join
GROUPS = {
  # name, the module's body, how it goes in, what is read, into what, more texts, the row that is asked
  "late" => [
    ["include", "def size_NUM = \"m\"", "kind.include LateNUM", "SubNUM.new.size_NUM", "SubNUM"],
    ["prepend", "def size_NUM = \"m\"", "kind.prepend LateNUM", "SubNUM.new.size_NUM", "SubNUM"],
    ["extend an object", "def size_NUM = \"m\"", "kind.extend LateNUM", "SubNUM::ROW.size_NUM", "SubNUM::ROW"],
    ["a module in it", "include PartNUM", "kind.include LateNUM", "SubNUM.new.size_NUM", "SubNUM", "module PartNUM\n  def size_NUM = \"p\"\nend\n"],
    ["a reader", "attr_reader :size_NUM", "kind.include LateNUM", "SubNUM.new.size_NUM", "SubNUM"],
  ],
  "sides" => [
    ["extend a class", "def label_NUM = \"m\"", "kind.extend LateNUM", "SubNUM.label_NUM", "SubNUM", "", "BaseNUM.label_NUM"],
    ["a concern's class methods", "extend ActiveSupport::Concern\n  class_methods do\n    def label_NUM = \"m\"\n  end", "kind.include LateNUM", "SubNUM.label_NUM", "SubNUM", "", "BaseNUM.label_NUM"],
    ["ClassMethods", "extend ActiveSupport::Concern\n  module ClassMethods\n    def label_NUM = \"m\"\n  end", "kind.include LateNUM", "SubNUM.label_NUM", "SubNUM", "", "BaseNUM.label_NUM"],
    ["an included block", "extend ActiveSupport::Concern\n  included do\n    def self.label_NUM = \"m\"\n  end", "kind.include LateNUM", "SubNUM.label_NUM", "SubNUM", "", "BaseNUM.label_NUM"],
  ],
  "evals" => [
    ["class_eval of a singleton class", "", "kind.class_eval { def label_NUM = \"m\" }", "BaseNUM.label_NUM", "BaseNUM.singleton_class", "", "BaseNUM.label_NUM"],
    ["class_eval", "", "kind.class_eval { def size_NUM = \"m\" }", "SubNUM.new.size_NUM", "SubNUM"],
    ["instance_eval", "", "kind.instance_eval { def label_NUM = \"m\" }", "SubNUM.label_NUM", "SubNUM", "", "BaseNUM.label_NUM"],
    ["define_method on a singleton class", "", "kind.define_method(:label_NUM) { \"m\" }", "BaseNUM.label_NUM", "BaseNUM.singleton_class", "", "BaseNUM.label_NUM"],
  ],
  # the columns, an association, and what Rails gives
  "rows" => [
    ["a column, include", "def name = 5", "kind.include LateNUM", "ReadsNUM.new.go", "Customer", "class ReadsNUM\n  def go = Customer.new(name: \"a\").name\nend\n", "ReadsNUM#go"],
    ["a column, prepend", "def email = 5", "kind.prepend LateNUM", "ReadsNUM.new.go", "Customer", "class ReadsNUM\n  def go = Customer.new(email: \"a\").email\nend\n", "ReadsNUM#go"],
    ["an object's column", "def quantity = \"q\"", "kind.extend LateNUM", "ReadsNUM.new.go", "ReadsNUM::ROW", "class ReadsNUM\n  ROW = Order.new\n  def go = ROW.quantity\nend\n", "ReadsNUM#go"],
    ["persisted?", "def persisted? = 5", "kind.include LateNUM", "ReadsNUM.new.go", "Customer", "class ReadsNUM\n  def go = Customer.new.persisted?\nend\n", "ReadsNUM#go"],
    ["a relation", "def exists?(*) = 5", "kind.prepend LateNUM", "ReadsNUM.new.go", "Customer.all.singleton_class.ancestors.find { _1.name == \"Customer::ActiveRecord_Relation\" }", "class ReadsNUM\n  def go = Customer.all.exists?\nend\n", "ReadsNUM#go"],
  ],
}.freeze
rows = GROUPS.fetch(ENV.fetch("GROUP")).reject { ENV["ONLY"] && !ENV["ONLY"].split(",").include?(_1.first) }.each_with_index.map { |row, index| row.map { _1.gsub("NUM", (index + 1).to_s) } }
write = { "vendor/tracking/tracking.rb" => TRACKING }
rows.each.with_index(1) do |(_, body, code, _, _, more), number|
  write["app/models/base#{number}.rb"] = "class Base#{number}\n  def size_#{number} = 1\n  def self.label_#{number} = 1\n  def kept_#{number} = 1\nend\n"
  write["app/models/sub#{number}.rb"] = "class Sub#{number} < Base#{number}\n  ROW = new\nend\n"
  write["lib/patches/late#{number}.rb"] = "#{"module Late#{number}\n  #{body}\nend\n" unless body.empty?}LATE#{number} = lambda do |kind|\n  #{code}\nend\n"
  (more || "").split(/^(?=class |module )/).each { |text| write["#{text.start_with?("class") ? "app/models" : "lib/patches"}/#{text[/\S+ (\w+)/, 1].gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rb"] = text }
end
SHOP = { "write" => write }.freeze
# What `bin/rails runner` prints for the files of write: each value as Ruby
# gives it, once the code after the boot has run. A case holds that value.
RUNS = rows.each.with_index(1).map { |(name, _, _, value, target), number| "LATE#{number}.(#{target}); puts [#{name.inspect}, (#{value}).inspect].join(\": \")\n" }.join
CASES = rows.each.with_index(1).flat_map do |(name, body, _, _, _, _, asked), number|
  [[name, nil, body.include?("= 5") ? "5" : (body.include?("attr_reader") ? "nil" : "\"m\""), asked || "Base#{number}#size_#{number}"],
   ["#{name}: another name", nil, "1", "Base#{number}#kept_#{number}"]]
end.freeze
