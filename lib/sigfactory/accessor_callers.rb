# frozen_string_literal: true
# rbs_inline: enabled

require_relative "writer_calls"

module Sigfactory
  # A fresh model has an intersection type. Erasing that part of every
  # receiver in WriterCalls would also count stores reached by other means.
  # Instead prove a small program of model factories, then check the exact
  # method the checker reached at every store. No parsing inside the rounds.
  module AccessorCallers
    INDIRECT = (ClosedWorld::SENDS + ClosedWorld::METHOD_OBJECTS + WriterCalls::EVALS +
      %i[assign_attributes attributes permit permit! instance_variable_set define_method alias_method]).freeze #: Array[Symbol]

    # Rails initializes these public-looking instance variables even
    # before the first checked store. The rest of the fresh record's
    # internals start with an underscore. Keep this contract local to
    # the version whose initialization path the fixture exercises.
    FRESH = %w[
      new_record attributes readonly previously_new_record destroyed marked_for_destruction
      destroyed_by_association primary_key strict_loading strict_loading_mode mutations_before_last_save
      mutations_from_database association_cache
    ].freeze #: Array[String]

    # @rbs texts: Hash[String, String]
    # @rbs writers: Array[[String, String]]
    # @rbs facts: Facts
    # @rbs unread: Hash[String, String]
    #: (Hash[String, String], Array[[String, String]], Facts, Hash[String, String]) -> Hash[[String, String], Array[[String, Integer]]]
    def self.sites(texts, writers, facts, unread)
      found = {} #: Hash[[String, String], Array[[String, Integer]]]
      return found unless facts.rails == "8.1.4.1"
      return found if INDIRECT.any? { unread.key?(_1.to_s) }

      writers.each do |owner, variable|
        name = variable.delete_prefix("@")
        short = owner.delete_prefix("::")
        next unless name.match?(/\A[a-z]\w*\z/) && !FRESH.include?(name)
        next if unread.key?(name) || unread.key?(short[/[a-z_]\w*/].to_s)

        model = facts.models.find { _1.name.delete_prefix("::") == short }
        next unless model && model.attributes.none? { _1.name == name }

        space = facts.namespaces.find { _1.name == short }
        next unless space && space.prepends.empty? && space.defined_methods.any? { _1.name == "#{name}=" && _1.attribute_writer }

        places = stores(texts, short, name)
        found[[owner, variable]] = places unless places.empty?
      end
      found
    end

    # The entire checked program consists of the abstract base, one
    # accessor declaration and factories. In particular a second class
    # body, a template, a callback or a parameter hash cannot add a call.
    # @rbs texts: Hash[String, String]
    # @rbs owner: String
    # @rbs name: String
    #: (Hash[String, String], String, String) -> Array[[String, Integer]]
    def self.stores(texts, owner, name)
      found = [] #: Array[[String, Integer]]
      classes = Set.new #: Set[String]
      texts.each do |path, text|
        tree = Prism.parse(text)
        return [] unless tree.success?

        tree.value.statements.body.each do |klass|
          return [] unless klass.is_a?(Prism::ClassNode) && klass.constant_path.is_a?(Prism::ConstantReadNode)
          return [] unless classes.add?(klass.constant_path.slice)

          body = klass.body
          return [] unless body.is_a?(Prism::StatementsNode)

          if klass.constant_path.slice == "ApplicationRecord"
            return [] unless klass.superclass&.slice == "ActiveRecord::Base" && body.slice == "primary_abstract_class"
            next
          end
          return [] unless klass.superclass&.slice == "ApplicationRecord"

          if klass.constant_path.slice == owner
            return [] unless body.body.one? && body.slice == "attr_accessor :#{name}"
          else
            body.body.each do |node|
              return [] unless node.is_a?(Prism::DefNode) && !node.receiver && !node.parameters
              lines = factory(node.body, owner, name)
              return [] if lines.empty?

              lines.each { found << [path, _1] }
            end
          end
        end
      end
      classes.include?(owner) && classes.include?("ApplicationRecord") && found.uniq == found ? found : []
    end

    # Only scalar literals enter and only a scalar read leaves. The local
    # cannot escape to another method, even as the result of the factory.
    # @rbs body: Prism::Node?
    # @rbs owner: String
    # @rbs name: String
    #: (Prism::Node?, String, String) -> Array[Integer]
    def self.factory(body, owner, name)
      return [] unless body.is_a?(Prism::StatementsNode)

      rows = body.body.dup
      first = rows.shift
      return [] unless first.is_a?(Prism::LocalVariableWriteNode) && first.value.slice == "#{owner}.new"
      return [] unless rows.pop&.slice == "#{first.name}.#{name}"

      lines = [] #: Array[Integer]
      rows.each do |call|
        return [] unless call.is_a?(Prism::CallNode) && call.name.to_s == "#{name}=" && !call.block
        local = call.receiver
        return [] unless local.is_a?(Prism::LocalVariableReadNode) && local.name == first.name

        args = call.arguments&.arguments
        return [] unless args && args.one?
        value = args.first
        return [] unless value.is_a?(Prism::StringNode) || value.is_a?(Prism::IntegerNode) || value.is_a?(Prism::SymbolNode)

        lines << call.location.start_line
      end
      lines
    end

    # @rbs sites: Hash[[String, String], Array[[String, Integer]]]
    # @rbs calls: Array[Parameters::Call]
    #: (Hash[[String, String], Array[[String, Integer]]], Array[Parameters::Call]) -> Array[Parameters::Call]
    def self.normalize(sites, calls)
      sites.each do |(owner, variable), places|
        method = "#{variable.delete_prefix("@")}="
        hits = calls.select { _1.name == method }
        next unless hits.map { [_1.path, _1.line] }.sort == places.sort
        next unless hits.all? do |call|
          call.kind == "typed" && call.reached == ["#{owner}##{method}"] &&
            [owner, "(#{owner} & #{owner}::_Unsaved)"].include?(call.receiver_type)
        end

        return hits.map { _1.with(receiver_type: owner) }
      end
      []
    end
  end
end
