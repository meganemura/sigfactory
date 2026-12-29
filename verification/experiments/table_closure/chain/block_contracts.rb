# frozen_string_literal: true

require "rbs"
require_relative "opaque_exits"

module Chain
  class BlockContracts
    def initialize
      @roles = Hash.new { |h,k| h[k] = Set.new }
    end

    def role(method)
      result = method.type.return_type
      case result
      when RBS::Types::Bases::Self then :self_type
      when RBS::Types::Variable
        result == method.block.type.return_type ? :block_type : :variable
      when RBS::Types::ClassInstance then :nominal
      when RBS::Types::Bases::Bool then :boolean
      else :other
      end
    end

    def read(items)
      items.each do |item|
        case item
        when RBS::AST::Members::MethodDefinition
          @roles[item.name] << :unknown if item.overloading?
          item.overloads.each do |overload|
            method = overload.method_type
            @roles[item.name] << role(method) if method.block
          end
        when RBS::AST::Members::Alias
          @roles[item.new_name] << :unknown
        else
          read(item.members) if item.respond_to?(:members)
        end
      end
    end

    def classify(names)
      sets = names.map { |name| @roles[name] }
      return :absent if sets.any?(&:empty?)
      roles = sets.reduce(:|)
      return :unknown if roles.include?(:unknown)
      roles.one? ? roles.first : :conflict
    end

    def self.core(project)
      version = File.read(File.join(project,"Gemfile.lock"))[/^    rbs \(([^)]+)\)$/,1]
      files = Dir.glob(File.join(project,"../gems/ruby/*/gems/rbs-#{version}/core/**/*.rbs"))
      raise "Missing core" unless version && files.any?
      index = new
      files.each { |file| index.read(RBS::Parser.parse_signature(File.read(file)).last) }
      index
    end

    def self.report(data,pairs,projects)
      indexes = pairs.map { |_,project| core(project) }
      selectors = []
      groups = Hash.new { |h,k| h[k] = Set.new }
      OpaqueExits.report(data,pairs.map(&:first),projects) do |i,id,calls,paid|
        label = indexes[i].classify(calls.map(&:name))
        groups[label] << [i,id]
        if label == :absent
          shape = calls.all? { |c| !c.receiver || Prism::SelfNode === c.receiver } ? :implicit_or_self : :explicit
          groups[[:absent,shape]] << [i,id]
          yield i,id,calls,paid if block_given? && shape == :implicit_or_self
          selectors << calls.map(&:name).uniq.sort if shape == :implicit_or_self
        end
      end
      sizes = selectors.tally.values.sort.reverse
      p distinct: sizes.size, largest: sizes.first, top_five: sizes.take(5).sum
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
