# frozen_string_literal: true

require_relative "singleton_sends"
require_relative "core_hypotheses"

module Chain
  class SingletonUnions < CoreHypotheses
    def tags(type)
      case type
      when RBS::Types::Union then type.types.flat_map { |t| tags(t) }
      when RBS::Types::Optional then tags(type.type) + ["nil"]
      else
        name = type.to_s.delete_prefix("::")
        [SCALARS.include?(name) || name == "nil" ? name : :unknown]
      end
    end

    def classify(names)
      return :unaligned unless names&.any?
      return :single if guess(names)
      sets = names.map { |name| @returns[name] }
      return :missing if sets.any?(&:empty?)
      types = sets.reduce(Set.new,:|)
      return :unknown if types.include?(:unknown)
      union = types.flat_map { |text| tags(RBS::Parser.parse_type(text)) }.uniq
      return :unknown if union.include?(:unknown) || union == ["nil"]
      union.include?("nil") ? :nullable : :union
    rescue RBS::ParsingError
      :unknown
    end

    def self.measure(data,runs,scans,pairs)
      indexes = pairs.map do |_,project|
        version = File.read(File.join(project,"Gemfile.lock"))[/^    rbs \(([^)]+)\)$/,1]
        files = Dir.glob(File.join(project,"../gems/ruby/*/gems/rbs-#{version}/core/**/*.rbs"))
        raise "Missing core" unless version && files.any?
        new.tap { |idx| files.each { |file| idx.read(File.read(file)) } }
      end
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless SingletonSends::KINDS.include?(kind)
        names = scans[i].selectors(data[i].first.rows.fetch(id),runs[i][5].fetch(id,[]))
        counts[indexes[i].classify(names)] += 1
        yield i,id,names if block_given? && indexes[i].classify(names) == :missing
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::SingletonSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::SingletonUnions.measure(data,runs,scans,pairs)
end
