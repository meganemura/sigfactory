# frozen_string_literal: true

# Calls of Rails whose block runs again, or after the call has ended, and stands on the list of calls that run it at once: a guard above
# them says nothing about a read inside. ONLY picks the forms (a comma list); `right` is the control.
made = lambda do |name, body, more = ""|
  { "app/models/#{name}_go.rb" => "class #{name.capitalize}Go\n  def initialize = @top = nil\n  def fill = @top = 1\n  def seen = @seen ||= []\n  def go(given = nil)\n    return 0 unless @top\n    #{body.gsub("\n", "\n    ")}\n    1\n  end\n#{more}\n  private\n\n  def show(top) = (seen << top; 1)\n  def drop = @top = nil\nend\n" }
end
ask = ->(name, given = "") { "one = #{name.capitalize}Go.new; one.fill; one.go(#{given}); $given = one.seen.last" }
collector = "ActionController::MimeResponds::Collector.new([], nil)"
ROWS = {
  "right" => [made.("right", "Coupon.transaction { show(@top) }"), ask.("right"), "1"],
  "listed" => [made.("listed", "Coupon.create([{ code: \"a\", percent: 1 }, { code: \"b\", percent: 1 }]) do |_|\n  show(@top)\n  drop\nend"), ask.("listed"), "nil"],
  "listed_bang" => [made.("bang", "Coupon.create!([{ code: \"a1\", percent: 1 }, { code: \"b1\", percent: 1 }]) do |_|\n  show(@top)\n  drop\nend"), ask.("bang"), "nil", "BangGo"],
  "built" => [made.("built", "Coupon.build([{ code: \"a\", percent: 1 }, { code: \"b\", percent: 1 }]) do |_|\n  show(@top)\n  drop\nend"), ask.("built"), "nil"],
  "formats" => [made.("formats", "given.json { show(@top) }\ndrop"), "kept = #{collector}; one = FormatsGo.new; one.fill; one.go(kept); kept.negotiate_format(ActionDispatch::Request.new(\"action_dispatch.request.formats\" => [Mime[:json]])); kept.response&.call; $given = one.seen.last", "nil"],
  "html" => [made.("html", "given.html { show(@top) }\ndrop"), "kept = #{collector}; one = HtmlGo.new; one.fill; one.go(kept); kept.negotiate_format(ActionDispatch::Request.new(\"action_dispatch.request.formats\" => [Mime[:html]])); kept.response&.call; $given = one.seen.last", "nil"],
  "text" => [made.("text", "given.text { show(@top) }\ndrop"), "kept = #{collector}; one = TextGo.new; one.fill; one.go(kept); kept.negotiate_format(ActionDispatch::Request.new(\"action_dispatch.request.formats\" => [Mime[:text]])); kept.response&.call; $given = one.seen.last", "nil"],
  "stream" => [made.("stream", "given.fetch(1) { show(@top) }\ndrop"), ask.("stream", "Concurrent::Map.new"), "1"],
  "each_later" => [made.("later", "@rows = Coupon.limit(1).load_async\n@rows.each { show(@top) }\ndrop"), ask.("later"), "nil", "LaterGo"],
  "notified" => [made.("told", "ActiveSupport::Notifications.instrument(\"a.b\") { show(@top) }", "  def watch = ActiveSupport::Notifications.subscribe(\"a.b\") { drop }\n"), "one = ToldGo.new; one.watch; one.fill; one.go; one.fill; one.go; $given = one.seen.last", "1", "ToldGo"],
  "saved" => [made.("saved", "Coupon.transaction do\n  Coupon.new(code: \"c\", percent: 1).save\n  show(@top)\nend"), ask.("saved"), "1"]
}.freeze
rows = ENV["ONLY"] ? ROWS.slice(*ENV["ONLY"].split(",")) : ROWS
SHOP = { "write" => rows.values.map(&:first).inject(:merge) }.freeze
CASES = rows.map { |name, (_, go, value, owner)| [name, go, value, "#{owner || "#{name.capitalize}Go"}#show(top)"] }.freeze
FORMS = ROWS.to_h { |name, (files, go, value)| [name, [files, go, value, nil]] }.freeze
