# frozen_string_literal: true

# The exception of a proc that returned the object is reached, and a method
# runs on it by a symbol made a proc with a name that no call spells (UnsharedObjects).
# control_shop_cases.rb has the same class without this.
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def weigh_in(item) = @seen = item\nend\n",
    "app/models/user_of.rb" => "class UserOf\n  MSG = [:weigh_in, :odd].freeze\n  def plain = Kept.new.weigh_in(1)\n  def made = proc { return Kept.new }\n  def go\n    made.call\n  rescue LocalJumpError => e\n    MSG.first.to_proc.call(e.exit_value, :odd)\n  end\nend\n"
  }
}.freeze
CASES = [["a symbol made a proc on the exception of a proc that returned the object", nil, ":odd", "Kept#weigh_in(item)"]].freeze
