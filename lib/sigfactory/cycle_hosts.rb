# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # A direct class-body include has an unknown module but a named host.
  # Preserve the ordinary holds for nested calls, hooks and unresolved hosts.
  module CycleHosts
    #: (Hash[String, String], Array[[String?, String]], Receivers::Hierarchy, Array[[String, Integer, String, String]]) -> Set[[String, String]]
    def self.disjoint(texts, mixins, hierarchy, reads)
      empty = Set.new #: Set[[String, String]]
      sites = mixins.filter_map { |name, place| place unless name }
      return empty if sites.empty?
      edges = reads.to_set { |_, _, a, b| [a, b] }
      names = edges.filter_map { |a, b| a if a != b && edges.include?([b, a]) }.uniq
      return empty if names.empty?
      return empty if %w[include append_features included].any? { ClosedWorld.may_define?(texts, _1) }

      hosts = {} #: Hash[String, String]
      texts.each do |path, text|
        result = Prism.parse(text)
        return empty unless result.success?
        result.value.statements.body.each do |node|
          next unless node.is_a?(Prism::ClassNode) && node.constant_path.is_a?(Prism::ConstantReadNode)
          body = node.body
          next unless body.is_a?(Prism::StatementsNode)
          body.body.each do |call|
            next unless call.is_a?(Prism::CallNode) && call.name == :include && !call.receiver && !call.block
            args = call.arguments&.arguments
            next unless args && args.one? && args.first.is_a?(Prism::CallNode)
            place = "#{path}:#{call.location.start_line}"
            return empty if hosts.key?(place)
            hosts[place] = node.constant_path.name.to_s
          end
        end
      end
      return empty unless sites.uniq.size == sites.size && sites.all? { hosts.key?(_1) }
      # Workspace normalizes both implicit roots to nil. Neither is disjoint.
      return empty unless (hierarchy.parents.keys & %w[Object BasicObject]).empty?
      written = texts.values.flat_map { Outline.constant_writes(_1) }
      return empty if written.include?(nil)
      hierarchy.parents.each_key do |owner|
        next if written.include?(owner)
        family = Receivers.ancestry(hierarchy.parents, owner).first + Receivers.descendants(hierarchy, owner)
        next unless family.all? { |klass| hierarchy.mixins.fetch(klass, []).empty? }
        next unless hosts.values.all? { |host| !written.include?(host) && !Receivers.related?(hierarchy.parents, owner, host) }
        names.each { |name| empty << ["::#{owner}", name] }
      end
      empty
    end
  end
end
