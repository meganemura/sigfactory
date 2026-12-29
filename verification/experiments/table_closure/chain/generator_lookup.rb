# frozen_string_literal: true

require_relative "joint_generators"

module Chain
  class GeneratorLookup < JointGenerators
    def self.lookup(modules,dest)
      name,singleton,method = dest
      base = name.sub(/::Generated(Association|Attribute)Methods$/,"")
      root = base.delete_prefix("::")
      family = modules.filter_map do |candidate,info|
        candidate if candidate == root || info.fetch("objects",[])&.include?(root)
      end
      return :unknown unless family.include?(root)
      results = family.map do |candidate|
        _,owner, = FieldLookup.first(modules,["::#{candidate}",singleton,method])
        owner.nil? ? :unknown : owner == dest ? :same : :shadow
      end
      return :shadow if results.include?(:shadow)
      return :unknown if results.include?(:unknown)
      family.one? ? :base_only : :with_descendants
    end

    def check(token,kind)
      status = super
      return status unless %i[metadata syntax].include?(status)
      self.class.lookup(@modules,JSON.parse(token.delete_prefix("external:")).first)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::GeneratorLookup.report(data,runs,pairs)
end
