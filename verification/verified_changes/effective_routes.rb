# frozen_string_literal: true

require_relative "route_snapshot"
require_relative "callback_snapshot"

module VerifiedChanges
  class EffectiveRoutes < RouteSnapshot
    def self.sample(controller, routes, key, expected)
      snap = CallbackSnapshot.capture(controller)
      matches = snap.entries.select { _1.name == expected.name }
      return unless matches.one? && matches.first.body == expected
      rows = table(routes, controller.controller_path, key, :all, [])
      [matches.first, rows] if rows
    rescue CallbackSnapshot::Unknown
      nil
    end

    # Counterfactual over the projected routes only. No controller is loaded.
    def self.sensitivity(root)
      projected = routes(File.read(File.join(root, "config/routes.rb")))
      samples = []
      gaps = 0
      each_request(root) do |controller, key, filter, names|
        rows = table(projected, controller, key, :all, [])
        gaps += 1 if filter == :only && rows && (names - rows.map(&:first)).any?
        [filter, :all].each do |mode|
          entry = CallbackSnapshot::Entry.new(:probe, nil, mode == :only ? [[:only, names]] : [], [])
          samples << (rows && %i[only all].include?(filter) ? [entry, rows] : nil)
        end
      end
      pairs = check_samples(samples).each_slice(2).to_a
      { app: File.basename(root), reads: pairs.size, missing_requested_actions: gaps, transitions: pairs.map { _1.join("/") }.tally }
    end

    def self.check_samples(samples)
      code = +"import EffectiveRoutes\nopen EffectiveRoutes CallbackSnapshot RouteSnapshot RouteRecheck\n"
      results = samples.each_with_index.map do |sample, i|
        next :unavailable unless sample
        entry, rows = sample
        ids = {}
        table = encode(rows, ids)
        guards = lambda do |filters|
          filters.map { |_, names| names.map { |name| ids[name] ||= ids.size } }.inspect
        end
        active = rows.select do |action, _|
          entry.positive.all? { |_, xs| xs.include?(action) } &&
            entry.negative.none? { |_, xs| xs.include?(action) }
        end
        ok = active.any? && active.all? { |_, rs| rs.any? && rs.all? { _1.last == :scalar } }
        code << "def e#{i} : Entry := ⟨0, #{guards.call(entry.positive)}, #{guards.call(entry.negative)}⟩\n"
        code << "def t#{i} : Table := #{table}\n"
        code << "example : selected e#{i} t#{i} = #{encode(active, ids)} := by decide\n"
        code << "example : review none (some (selected e#{i} t#{i})) = .#{ok ? :renewed : :insufficient} := by decide\n"
        code << "def proof#{i} := applies e#{i} t#{i} none (Or.inr (by decide))\n" if ok
        ok ? :renewed : :insufficient
      end
      unless samples.compact.empty?
        Constructor.verify(code, models: ReaderContracts::MODELS +
          %w[CallbackRoot FinderCallback RouteCapture RouteFamily ResourceProjection RouteSnapshot RouteRecheck CallbackSnapshot EffectiveRoutes])
      end
      results
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::EffectiveRoutes.sensitivity(_1) }) if $PROGRAM_NAME == __FILE__
