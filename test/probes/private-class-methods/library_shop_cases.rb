# A library's module that goes into a class calls the class's private methods
# on self: one that a method extends it with after the boot, and one whose
# `included` block runs on the class. The control has a name no library calls.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/desk31.rb" => "class Desk31\n  def self.run = validates_with(\"a\")\n  def self.validates_with(text, *) = text.upcase + \"b\"\n  private_class_method :validates_with\nend\n",
    "app/models/go31.rb" => "class Go31\n  def go = Desk31.extend(ActiveModel::Validations::HelperMethods).validates_presence_of(:a)\nend\n",
    "app/models/desk32.rb" => "class Desk32\n  def self.run = helper_method(\"a\")\n  def self.helper_method(text) = text.to_s + text.upcase\n  private_class_method :helper_method\n  include ActionController::Cookies\nend\n",
    "app/models/desk33.rb" => "class Desk33\n  def self.run = stow33(\"a\")\n  def self.stow33(text) = text.upcase + \"b\"\n  private_class_method :stow33\nend\n"
  }
}.freeze
CASES = [
  ["a module extended after the boot", nil, ":odd", "Desk31#self.validates_with(text)"],
  ["the block of included", nil, ":odd", "Desk32#self.helper_method(text)"],
  ["control, a name of the app's own", nil, "\"a\"", "Desk33#self.stow33(text)"]
].freeze
