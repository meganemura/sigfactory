class ChkTwo
  def at = Time.current
  def a = "abc".truncate(2).upcase
  def b(x) = "abc".truncate(2, x)
  def c = "abc".truncate(2, omission: "…", separator: " ").upcase
  def d = "a_b".parameterize(separator: "_", preserve_case: true).size
  def e = { a: 1, b: nil }.compact_blank.transform_values { |v| v + 1 }.fetch(:a) + 1
  def f = { a: "x" }.compact_blank.each { |k, v| [k.to_s, v.upcase] }
  def g = ["a", nil, ""].compact_blank.first.upcase
  def h = [1, nil].compact_blank.sum + 1
  def i = [["a", nil]].compact_blank.to_h
  def j = %w[a b].to_sentence(two_words_connector: " or ").html_safe
  def k = (at - 1.hour).to_date
  def l = (at - at).round / 60
  def m = (at - Time.now).to_i
  def n = (at - 5).change(hour: 3).iso8601
  def o = at.change(usec: 0) == at
  def p(t = nil) = (at - (t || at)).to_f
  def q = "Foo::Bar".demodulize.underscore.singularize.to_sym
  def r = ActiveSupport::JSON.encode({ a: 1 }).bytesize
  def s = ActiveSupport::Digest.hexdigest("a").first(3)
  def t = " a  b ".squish.split(" ").map(&:to_sym)
  def u = "abc".remove("a", /b/).presence || "z"
  def v = [1, 2].compact_blank.each_slice(2).to_a.first.first
  def w = ENV.to_h.compact_blank.keys.first&.upcase
end
