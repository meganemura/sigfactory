SHOP = {
  "write" => {
    "app/models/f_id.rb" => "class FId\n  def ==(other) = :same\n  def label = self == 1\n  def title = \"t\"\nend\n",
    "app/models/f_sub.rb" => "class FSub < FId\n  include Comparable\nend\n",
    "app/models/f_state.rb" => "class FState\n  def persisted? = :maybe\n  def label = persisted?\n  def to_s = :state\n  def two = to_s\nend\n",
    "app/models/f_form.rb" => "class FForm < FState\n  include ActiveModel::Model\nend\n",
    "app/models/f_up.rb" => "class FUp\n  define_method(:to_s) { :up }\nend\n",
    "app/models/f_down.rb" => "class FDown < FUp\n  def to_s = super\nend\n",
    "app/models/f_if.rb" => "class FIf\n  def to_s = :up if true\nend\n",
    "app/models/f_then.rb" => "class FThen < FIf\n  def to_s = super\nend\n",
    "app/models/f_m.rb" => "module FM\n  def title = \"t\"\nend\n",
    "app/models/f_c.rb" => "class FC\n  def title = 1\n  def two = title\nend\nclass FD < FC\n  include FM if true\nend\nclass FC\n  include FM\nend\n",
    "app/models/f_late.rb" => "module FLate\n  def self.run = yield\nend\n",
    "app/models/f_block.rb" => "class FBase\n  def title = \"t\"\n  def label = title\nend\nFLate.run do\n  class FBlock < FBase\n    def title = 1 if true\n    def to_s = :b unless false\n  end\nend\n",
    "app/models/f_err.rb" => "class FErr < StandardError\n  def to_s = :err\n  def message = super\nend\n"
  }
}.freeze
CASES = [
  ["ctl", nil, "\"t\"", "FId#title"],
  ["Comparable below", nil, "false", "FId#label"],
  ["ActiveModel::Model below", nil, "false", "FState#label"],
  ["ctl library name", nil, ":state", "FState#two"],
  ["super to define_method", nil, ":up", "FDown#to_s"],
  ["super to a def in an if", nil, ":up", "FThen#to_s"],
  ["C with a conditional include", nil, "\"t\"", "FC#two"],
  ["block class, conditional def", nil, "1", "FBase#label"],
  ["block class, its conditional def", nil, "1", "FBlock#title"],
  ["message by to_s", nil, ":err", "FErr#message"]
].freeze
