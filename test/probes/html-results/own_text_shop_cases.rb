# A booted app with values whose class decides what raw and safe_join give:
# an html_safe of their own, on a subclass of String and on what to_s or
# join gives.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/helpers/money_helper.rb" => <<~RUBY,
    module MoneyHelper
      def amount(cents) = format("%d cents", cents)
      def odd_raw = raw(OddText.new)
      def own_raw = raw(LoudText.new("a"))
      def own_safe = LoudText.new("a").html_safe
      def odd_join = safe_join(OddRows.new)
      def loud_join = safe_join(LoudRows.new)
    end
  RUBY
  "app/models/odd_text.rb" => "class OddText\n  def to_s = Struct.new(:html_safe).new(7)\nend\n",
  "app/models/loud_text.rb" => "class LoudText < String\n  def to_s = self\n  def html_safe = 7\nend\n",
  "app/models/odd_rows.rb" => "class OddRows\n  def flatten = self\n  def map!(...) = self\n  def join(*) = OddText.new.to_s\nend\n",
  "app/models/loud_rows.rb" => "class LoudRows < Array\n  def flatten(*) = dup\n  def join(*) = LoudText.new(\"a\")\nend\n"
} }.freeze
CASES = [
  ["HO raw of an object whose to_s gives no String", nil, "7", "MoneyHelper#odd_raw"],
  ["HO raw of a String with an html_safe of its own", nil, "7", "MoneyHelper#own_raw"],
  ["HO html_safe of such a String", nil, "7", "MoneyHelper#own_safe"],
  ["HO safe_join of an object that is no Array", nil, "7", "MoneyHelper#odd_join"],
  ["HO safe_join of an Array whose join gives such a String", nil, "7", "MoneyHelper#loud_join"]
].freeze
