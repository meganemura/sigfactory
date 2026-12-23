# The app's plain code around the methods, with nothing of theirs replaced.
SHOP = { "write" => { "app/models/one_probe.rb" => <<~RUBY } }.freeze
  class OneProbe
    OPTS = { omission: :xx }.freeze
    def at = Time.current
    def cut_control = "abcdef".truncate(5)
    def cut_hash = "abcdef".truncate(1, **{ omission: :xx })
    def cut_opts(**opts) = "abcdef".truncate(1, **opts)
    def cut_go = cut_opts(omission: :xx)
    def cut_const = "abcdef".truncate(1, **OPTS)
    def cut_splat = "abcdef".truncate(*[1], omission: :xx)
    def slug = "Ü ber".parameterize(separator: "-")
    def between = at - at
    def spans = [at].map(&at.method(:-)).first
    def folded = [at, 1.day].inject(:-)
    def folded2 = [at, 1.day, 1.day].reduce { |a, b| a - b }
    def pairs = { a: [1], b: [] }.compact_blank
    def pairs_default = Hash.new { |h, k| h[k] = 7 }.compact_blank
    def pairs_params = ActionController::Parameters.new(a: 1).to_unsafe_h.compact_blank
    def list_rel = Order.all.to_a.compact_blank
    def signed = ActiveRecord::SignedId rescue 1
    def gid = Order.first_or_create!(status: "pending").to_sgid.to_s
    def single = "x".singularize(:xx)
  end
RUBY
CASES = [
  ["truncate control", nil, "'ab...'", "OneProbe#cut_control"],
  ["truncate, a hash splat", nil, ":xx", "OneProbe#cut_hash"],
  ["truncate, options handed on", nil, ":xx", "OneProbe#cut_opts"],
  ["truncate, a constant splat", nil, ":xx", "OneProbe#cut_const"],
  ["truncate, a list splat", nil, ":xx", "OneProbe#cut_splat"],
  ["parameterize", nil, "OneProbe.new.slug", "OneProbe#slug"],
  ["minus control", nil, "OneProbe.new.between", "OneProbe#between"],
  ["minus by a method object", nil, "OneProbe.new.spans", "OneProbe#spans"],
  ["minus by inject", nil, "OneProbe.new.folded", "OneProbe#folded"],
  ["minus by reduce", nil, "OneProbe.new.folded2", "OneProbe#folded2"],
  ["compact_blank of a hash", nil, "OneProbe.new.pairs", "OneProbe#pairs"],
  ["compact_blank of a hash with a default", nil, "OneProbe.new.pairs_default[:q]", "OneProbe#pairs_default"],
  ["compact_blank of params", nil, "OneProbe.new.pairs_params", "OneProbe#pairs_params"],
  ["singularize with a locale", nil, "OneProbe.new.single", "OneProbe#single"]
].reject { _1[0].include?("with a default") }.freeze
