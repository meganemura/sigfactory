# frozen_string_literal: true

require "rbs"
require_relative "missing_anchors"

module Chain
  class CoreHypotheses
    SCALARS = %w[bool String Integer Float Symbol].freeze

    def initialize
      @returns = Hash.new { |h,k| h[k] = Set.new }
    end

    def visit(items)
      items.each do |item|
        if RBS::AST::Members::MethodDefinition === item && item.kind != :singleton
          item.overloads.each do |overload|
            @returns[item.name.to_s] << overload.method_type.type.return_type.to_s.delete_prefix("::")
          end
        elsif RBS::AST::Members::Alias === item && item.kind != :singleton
          @returns[item.new_name.to_s] << :unknown
        elsif item.respond_to?(:members)
          visit(item.members)
        end
      end
    end

    def read(text)
      visit(RBS::Parser.parse_signature(text).last)
    end

    def guess(names)
      return if names.empty?
      tags = names.map { |name| @returns[name] }
      return unless tags.all?(&:one?)
      types = tags.map(&:first).uniq
      types.first if types.one? && SCALARS.include?(types.first)
    end

    def self.report(data,runs,pairs)
      entries = data.flat_map.with_index do |row,i|
        project = pairs[i].last
        version = File.read(File.join(project,"Gemfile.lock"))[/^    rbs \(([^)]+)\)$/,1]
        files = Dir.glob(File.join(project,"../gems/ruby/*/gems/rbs-#{version}/core/**/*.rbs"))
        raise "Missing core" unless version && files.any?
        index = new
        files.each { |file| index.read(File.read(file)) }
        MissingAnchors.new(row).classify.filter_map do |id,kind|
          next unless kind == :root
          edges = row.first.rows.fetch(id).reject { |e| e.kind == :gate }
          next unless edges.any? && edges.all? { |e| e.requires.include?(:free_result) }
          names = runs[i][5].fetch(id).map { |r| r.last.last }
          [[i,id],index.guess(names)]
        end
      end
      base,followers = PaidLimits.measure(data,nil)
      p entries.size,entries.map(&:last).tally,entries.reject { |key,_| base.include?(key) || followers.include?(key) }.map(&:last).tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CoreHypotheses.report(data,runs,pairs)
end
