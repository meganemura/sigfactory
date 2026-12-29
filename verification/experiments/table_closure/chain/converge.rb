# frozen_string_literal: true

require_relative "field_lookup"

module Chain
  class Converge < FieldLookup
    def self.family(modules, classes, name)
      rows = classes.map { FieldLookup.first(modules, [_1, false, name]) }
      positive = rows.select { _1[1] }
      { classes: positive.size, entries: positive.uniq, incomplete: rows.count { %i[gap no_chain opaque].include?(_1.first) } }
    end

    def record(node, arg, kind)
      super
      return unless @routes.last[1] == :receiver
      name = node.name.to_s
      family = @families[name] ||= Converge.family(@modules, @classes, name)
      entries = family[:entries]
      @summary[:total] += 1
      @summary[:incomplete] += 1 if family[:incomplete].positive?
      if entries.empty?
        @summary[:none] += 1
      elsif entries.one?
        @summary[family[:classes] == 1 ? :one : :shared] += 1
        @summary[:complete_single] += 1 if family[:incomplete].zero?
        status, owner, info = entries.first
        singleton = @singletons[name] ||= @modules.keys.map { FieldLookup.first(@modules, [_1, true, name]) }.uniq
        wider = (singleton.select { _1[1] } - entries).any?
        gap = singleton.any? { %i[gap no_chain opaque].include?(_1.first) }
        @summary[:wider] += 1 if wider
        @summary[:other_gap] += 1 if gap
        named_gap = @named.fetch(name) do
          @named[name] = @modules.each_key.any? do |k|
            k.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/) &&
              %i[gap no_chain opaque].include?(FieldLookup.first(@modules, [k, true, name]).first)
          end
        end
        @summary[:named_gap] += 1 if named_gap
        @summary[:both_single] += 1 unless wider || gap || family[:incomplete].positive?
        @summary[status] += 1
        body = local_body(owner, info)
        result = Binding.match(body.parameters, node) if body&.parameters
        if result.is_a?(Hash) && result.values.any? { |k, v| k == :actual && v.equal?(arg) }
          @summary[:mapped] += 1
          param = result.find { |_, (k, v)| k == :actual && v.equal?(arg) }.first
          @slots << [parameter_id(owner, param), field(@key, arg.name), wider || gap || family[:incomplete].positive?]
        end
      else
        @summary[:many] += 1
      end
    end

    def converge(modules)
      @families = {}
      @singletons = {}
      @named = {}
      @slots = []
      @summary = Hash.new(0)
      @classes = modules.keys.select { modules[_1]["class"] }
      measure_lookup(modules)
      yield @families if block_given?
      @summary.merge(names: @families.size, targets: @slots.map(&:first).uniq.size,
                     retained: @slots.count { !_1.last }, original: @slots.count { graph.rows.key?(_1.first) })
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::Converge.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  scan.index_files(ARGV.first, ARGV.last)
  modules = JSON.parse(File.read(File.join(ARGV.last, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.converge(modules)
end
