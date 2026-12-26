# frozen_string_literal: true

require "net/http"

# A length of time that reaches a number of a library by a write that the
# checker gives no call for, from a place that no name of a length leads to.
# Each form has a number of its own, since a held name is held everywhere.
LENGTH = "Instance[%w[ActiveSupport::Duration Object ActiveSupport::Tryable Kernel BasicObject]]"
FORMS = {
  "a member of a Struct" => ["open_timeout", "Span = Struct.new(:length)\n  def span = Span.new(1.hour)", "span.length"],
  "a member of a Data" => ["read_timeout", "Span = Data.define(:until)\n  def span = Span.new(until: 1.hour)", "span.until"],
  "an element pushed to a list" => ["write_timeout", "def list = (found = []; found << 1.hour; found)", "list.first"],
  "what a block gives" => ["keep_alive_timeout", "def ask = odd { 1.hour }", "yield"],
  "what an alias gives" => ["ssl_timeout", "def pause = 1.hour\n  alias slow pause", "slow"],
  "what a pattern takes" => ["continue_timeout", "", "gap", "{ gap: 1.hour } => { gap: }"],
  "a value with no type, by the writer itself" => ["verify_depth", "def self.waits(options) = [options, 2].first[:wait]", "", "http = Net::HTTP.new(\"a\")\n    http.verify_depth = Line6.waits({ wait: 1.hour })"],
  "a number (right)" => ["max_retries", "def wait = 1.hour", "3"]
}.freeze
SHOP = {
  "write" => FORMS.each_with_index.to_h do |(_, (name, inner, value, before)), at|
    ["app/models/line#{at}.rb", "require \"net/http\"\n\nclass Line#{at}\n  #{inner}\n#{"\n  def ask = odd\n" unless inner.include?("def ask")}\n  def odd\n    #{before}\n    #{before.to_s.start_with?("http") ? "" : "http = Net::HTTP.new(\"a\")\n    http.#{name}, rest = #{value}, 2"}\n    http.#{name}\n  end\nend\n"]
  end
}.freeze
CASES = FORMS.each_with_index.map { |(name, (_, _, value)), at| [name, nil, name.end_with?("(right)") ? value : LENGTH, "Line#{at}#odd"] }.freeze
