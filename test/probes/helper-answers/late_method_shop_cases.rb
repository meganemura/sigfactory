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
  LATE.(8, "")
].reduce(:merge) }.freeze
CASES = [
  ["HL1 helper_method in a class method", nil, "1", "HlAsk1Helper#hl_ask1"],
  ["HL8 (right) nothing after the boot", nil, "\"a\"", "HlAsk8Helper#hl_ask8"]
].freeze
