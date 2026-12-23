# An attribute writer gives back what it is handed, unless another definition takes its place.
# Each writer is handed 1, and `Value` is the type of "the argument itself".
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/conf_zero.rb" => "module ConfZero\n  mattr_accessor :size\nend\n",
    "app/models/conf_three.rb" => "module ConfThree\n  mattr_accessor :size\n  singleton_class.define_method(%w[size =].join) { |v| :odd }\nend\n",
    "app/models/conf_caller.rb" => "class ConfCaller\n  def go\n    ConfZero.size = 1\n    ConfThree.size = 1\n  end\n\n  def note(label)\n    label.text = 1\n    label.notes = {}\n  end\nend\n",
    "app/models/crate_label.rb" => "class CrateLabel\n  attr_writer :text, :color, :notes\n\n  class << self\n    attr_writer :maker\n  end\nend\n",
    "app/models/crate_stamp.rb" => "class CrateStamp\n  attr_writer :ink\n\n  def self.dry(name) = define_method(name) { |_value| :odd }\nend\n",
    "app/models/crate_lid.rb" => "class CrateLid\n  attr_writer :knob\nend\n",
    "lib/tasks/crates.rake" => "task lids: :environment do\n  CrateLid.class_eval do\n    def knob=(_value)\n      :odd\n    end\n  end\nend\n"
  }
}.freeze
CASES = [
  ["mattr_accessor of a module", nil, "1", "ConfZero.size="],
  ["mattr_accessor under a definer of a computed name", nil, ":odd", "ConfThree.size="],
  ["attr_writer of a class", nil, "1", "CrateLabel#text="],
  # The type would ask for an annotation of the empty hash at that write.
  ["attr_writer that a text hands an empty hash", nil, "{}", "CrateLabel#notes="],
  ["attr_writer of the class itself", nil, "1", "CrateLabel.maker="],
  ["attr_writer under a definer of a computed name", nil, ":odd", "CrateStamp#ink="],
  ["attr_writer that a Rake task replaces", nil, ":odd", "CrateLid#knob="]
].freeze
