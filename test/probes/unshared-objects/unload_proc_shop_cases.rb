# frozen_string_literal: true

# The class that the autoloader hands to on_unload is reached, and a method
# runs on it by a symbol made a proc with a name that no call spells (UnsharedObjects).
# control_shop_cases.rb has the same class without this.
SHOP = {
  "write" => {
    "app/models/kept.rb" => "class Kept\n  def weigh_in(item) = @seen = item\nend\n",
    "app/models/user_of.rb" => "class UserOf\n  MSG = [:weigh_in, :odd].freeze\n  def plain = Kept.new.weigh_in(1)\n  def go\n    plain\n    Rails.autoloaders.main.reload\n    MSG.first.to_proc.call(FOUND.last.new, :odd)\n  end\nend\n",
    "config/initializers/found.rb" => "FOUND = []\nRails.autoloaders.main.on_unload { |path, value, _| FOUND << value }\n"
  }
}.freeze
CASES = [["a symbol made a proc on the class that the autoloader hands to on_unload", nil, ":odd", "Kept#weigh_in(item)"]].freeze
