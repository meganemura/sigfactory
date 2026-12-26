# frozen_string_literal: true

# A copy of a module has its methods, so a class that mixes in the copy runs
# them too, whether the name of the variable is computed or written out. A
# rule of the inflections stated after the boot changes the name.
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => {
    "app/models/twin_card.rb" => "class TwinCard\n  include TwinCopy\n  include PlainCopy\n\n  def initialize\n    @twin = \"a\"\n    @plain = \"a\"\n  end\n\n  def twin_read = @twin\n  def plain_read = @plain\nend\n",
    "app/models/first_card.rb" => "class FirstCard\n  include TwinMarks\n  include PlainMarks\nend\n",
    "app/models/concerns/twin_marks.rb" => "module TwinMarks\n  def twin_mark = tap { twin_write }\n  def twin_write = instance_variable_set(\"@\#{self.class.to_s.remove(\"Card\").underscore}\", 1)\nend\n",
    "app/models/concerns/twin_copy.rb" => "TwinCopy = TwinMarks.clone\n",
    "app/models/concerns/plain_marks.rb" => "module PlainMarks\n  def plain_mark = tap { @plain = 1 }\nend\n",
    "app/models/concerns/plain_copy.rb" => "PlainCopy = PlainMarks.dup\n",
    "app/models/leaf_card.rb" => "class LeafCard\n  include LeafMarks\n\n  def initialize = @note = \"a\"\n  def leaf_read = @note\nend\n",
    "app/models/concerns/leaf_marks.rb" => "module LeafMarks\n  def leaf_mark = tap { leaf_write }\n  def leaf_write = instance_variable_set(\"@\#{self.class.to_s.remove(\"Card\").underscore.pluralize}\", 1)\nend\n",
    "app/services/words.rb" => "class Words\n  def self.learn = ActiveSupport::Inflector.inflections(:en) { |rules| rules.irregular(\"leaf\", \"note\") }\nend\n"
  }
}.freeze
CASES = [
  ["CN a copy of the module", nil, "1", "TwinCard#twin_read"],
  ["CN a copy of a module that names its variable", nil, "1", "TwinCard#plain_read"],
  ["CN a rule of the inflections stated later", nil, "1", "LeafCard#leaf_read"]
].freeze
