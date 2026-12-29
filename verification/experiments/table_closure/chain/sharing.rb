# frozen_string_literal: true

require_relative "unions"

module Chain
  # Compare partitions of the same external leaves, keeping every
  # equation unchanged. All keys are local to one application.
  class Sharing
    def initialize(scan)
      @model = Unions.new(scan)
      @calls = scan.contracts.to_h { |sig, entries| [entries.first.first, sig] }
      @targets = Hash.new { |h, id| h[id] = Set.new }
      @model.rows.each { |target, (keys, _)| keys.each { @targets[_1] << target } }
      @profiles = Hash.new { |h, k| h[k] = Set.new }
      @calls.each_value { |name, args, origin| @profiles[origin] << [name, args] }
    end

    def group(sig, mode)
      name, args, origin = sig
      key = [name, args]
      return key if mode == :shape
      return sig if mode == :origin
      kind = origin.is_a?(String) ? origin[0] : (origin.first == :site ? :site : :call)
      return sig if kind == :site
      key << kind
      key << @profiles.fetch(origin) if mode == :profile
      key
    end

    def measure(mode)
      assignments = @calls.to_h do |id, sig|
        value = case mode
                when :support then @targets[id]
                when :support_shape then [@targets[id], group(sig, :shape)]
                else group(sig, mode)
                end
        [id, value]
      end
      rows = @model.rows.transform_values { |keys, fixed| [keys.map { assignments.fetch(_1) }.to_set, fixed] }
      required = rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      used = @model.rows.values.reduce(Set.new) { |set, (keys, _)| set | keys }
      shared = assignments.slice(*used.to_a).values.tally
      spill = @model.rows.values.map do |keys, _|
        keys.map { assignments.fetch(_1) }.uniq.sum { shared.fetch(_1) } - keys.size
      end
      singles = rows.values.filter_map { |keys, _| keys.first if keys.one? }.tally
      { required: required.size, reused: shared.values.count { _1 > 1 },
        origins: shared.values.sum, largest: shared.values.max, one: singles.values.sum,
        best: singles.values.max, top10: singles.values.max(10).sum,
        affected: spill.count(&:positive?), added: spill.sum, joint: rows.size - singles.values.sum }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require_relative "../input"
  ARGV.each do |root|
    scan = Chain::Contracts.new(:origin).initialize_mode([:branch, :short_circuit])
    scan.scan(Prism.parse(Input.read(root)).value)
    scan.build
    model = Chain::Sharing.new(scan)
    %i[shape kind profile origin support_shape support].each { |mode| p mode => model.measure(mode) }
  end
end
