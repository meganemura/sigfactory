# frozen_string_literal: true

# As shop_cases, where a class method that runs after the boot gives the
# views of a mailer another helper, or a method of its own by helper_method.
# The other helpers are no file of app/helpers, so no controller mixes them in.
OTHER = ->(key) { { "app/models/hl_other#{key}_helper.rb" => "module HlOther#{key}Helper\n  def hl_word#{key} = 1\nend\n" } }
LATE = lambda do |key, body, more = {}|
  { "app/helpers/hl_word#{key}_helper.rb" => "module HlWord#{key}Helper\n  def hl_word#{key} = \"a\"\nend\n",
    "app/helpers/hl_ask#{key}_helper.rb" => "module HlAsk#{key}Helper\n  def hl_ask#{key} = hl_word#{key}\nend\n",
    "app/mailers/hl_late#{key}_mailer.rb" => "class HlLate#{key}Mailer < ActionMailer::Base\n  helper :hl_ask#{key}, :hl_word#{key}\n#{body}end\n" }.merge(more)
end
SHOP = { "write" => [
  { "app/controllers/hl_pages_controller.rb" => "class HlPagesController < ActionController::Base\nend\n" },
  LATE.(1, "  def self.open_up = helper_method(:hl_word1)\n  def hl_word1 = 1\n"),
  LATE.(2, "  def self.open_up = helper(:hl_other2)\n", OTHER.(2)),
  LATE.(3, "", OTHER.(3).merge("app/models/hl_opener.rb" => "class HlOpener\n  def self.run(mailer) = mailer.helper(\"hl_other3\")\nend\n")),
  LATE.(4, "  def self.open_up = helper { def hl_word4 = 1 }\n"),
  LATE.(5, "  def self.open_up(name = %w[hl_ other5].join) = helper(name)\n", OTHER.(5)),
  LATE.(6, "  before_action { self.class.helper_method(:hl_word6) }\n  def hl_word6 = 1\n"),
  LATE.(7, "  def self.open_up = helper(HlOther7Helper)\n", OTHER.(7)),
  LATE.(8, "")
].reduce(:merge) }.freeze
CASES = [
  ["HL1 helper_method in a class method", nil, "1", "HlAsk1Helper#hl_ask1"],
  ["HL2 helper by a symbol in a class method", nil, "1", "HlAsk2Helper#hl_ask2"],
  ["HL3 helper by a string from another class", nil, "1", "HlAsk3Helper#hl_ask3"],
  ["HL4 helper with a block in a class method", nil, "1", "HlAsk4Helper#hl_ask4"],
  ["HL5 helper by a computed name", nil, "1", "HlAsk5Helper#hl_ask5"],
  ["HL6 helper_method from an action", nil, "1", "HlAsk6Helper#hl_ask6"],
  ["HL7 helper by the module in a class method", nil, "1", "HlAsk7Helper#hl_ask7"],
  ["HL8 (right) nothing after the boot", nil, "\"a\"", "HlAsk8Helper#hl_ask8"]
].freeze
