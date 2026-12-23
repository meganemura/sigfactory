class ChkProbe
  def at = Time.current
  def flag = [true, false].sample
  def either = (at - (flag ? at : 3)).to_s
  def shown = (at - (flag ? Time.now : 3.days)).strftime("%H")
  def ago(span) = (at - span).strftime("%H")
  def spans = [at].map(&at.method(:-))
  def cut = "abcdef".truncate(1, **{ omission: "x" }).upcase
  def cut2(**o) = "abcdef".truncate(1, **o).to_proc
  def listed = [nil, "a"].compact_blank.map(&:upcase)
  def pairs = { "a" => nil, "b" => 1 }.compact_blank.sum { |_, v| v + 1 }
  def folded = [1.day].inject(at) { |a, b| a - b }.strftime("%H")
  def slug = "a b".parameterize.presence&.upcase
  def body(order) = (at - order.created_at).to_i
end
