# frozen_string_literal: true
# rbs_inline: enabled

require_relative "../trees"

module Sigfactory
  # A foreign key constrains the saved row, not pending edits to the
  # object. Use the key name rather than the receiver spelling: another
  # local, an argument or a form can write to that same object.
  module PendingAssociations
    BULK = %i[update update! update_attributes update_attributes! assign_attributes attributes= update_columns].freeze #: Array[Symbol]
    SINGLE = %i[[]= write_attribute _write_attribute update_attribute update_attribute! update_column].freeze #: Array[Symbol]
    SENDS = %i[send public_send __send__].freeze #: Array[Symbol]

    # A text with none of these writes no association.
    WRITES = /=|update|assign_attributes|write_attribute|permit|build_|create_/ #: Regexp

    #: (Prism::Node?) -> String?
    def self.key(node)
      node.unescaped if node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)
    end

    #: (Prism::Node?) -> Array[String?]
    def self.keys(node)
      case node
      when Prism::HashNode, Prism::KeywordHashNode
        node.elements.flat_map do |entry|
          entry.is_a?(Prism::AssocNode) ? [key(entry.key)] : keys(entry.value)
        end
      when Prism::CallNode
        return [nil] unless node.name == :permit

        (node.arguments&.arguments || []).flat_map { |arg| arg.is_a?(Prism::KeywordHashNode) ? keys(arg) : [key(arg)] }
      else [nil]
      end
    end

    # The nil key denotes a bulk write whose keys are unknown.
    #: (Prism::CallNode) -> Array[String?]
    def self.written(call)
      name = call.name
      args = call.arguments&.arguments || []
      if SENDS.include?(name)
        sent = key(args.first) or return []
        name = sent.to_sym
        args = args.drop(1)
      end
      if (constructor = /\A(?:build|create)_(\w+)!?\z/.match(name.to_s))
        return [constructor[1]]
      end
      return [key(args.first)] if SINGLE.include?(name)
      return keys(args.last) if BULK.include?(name) && !args.empty?
      return keys(call) if name == :permit
      return [name.to_s.delete_suffix("=")] if name.to_s.end_with?("=")

      []
    end

    # Each writer that some name of the pending keys can stand for.
    #: (Array[Facts::Model]) -> Array[String]
    def self.writers(models)
      models.flat_map do |model|
        singular = model.associations.reject(&:collection)
        [*singular.flat_map { [_1.name, *_1.foreign_key] }, *model.aliases.keys].map { "#{_1}=" }
      end.uniq
    end

    # A class that answers the writer itself keeps the value on itself, as
    # `Current.user = user` does, so no record is written there. `apart`
    # has the last names of such classes, by the writer.
    #: (Prism::Node?, String, Hash[String, Set[String]]) -> bool
    def self.apart?(receiver, writer, apart)
      name = case receiver
             when Prism::ConstantReadNode, Prism::ConstantPathNode then receiver.name
             end
      name ? apart.fetch(writer, Set.new).include?(name.to_s) : false
    end

    # The name of each value that a text writes; nil stands for a bulk write
    # whose keys the text does not show.
    #: (String, Hash[String, Set[String]]) -> Set[String?]
    def self.names_in(text, apart)
      names = Set.new #: Set[String?]
      Trees.nodes(Trees.of(text).value).each do |node|
        case node
        when Prism::CallNode then names.merge(written(node)) unless apart?(node.receiver, node.name.to_s, apart)
        when Prism::CallTargetNode then names << node.name.to_s.delete_suffix("=") unless apart?(node.receiver, node.name.to_s, apart)
        when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode
          names << node.write_name.to_s.delete_suffix("=") unless apart?(node.receiver, node.write_name.to_s, apart)
        when Prism::IndexTargetNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode
          names << key(node.arguments&.arguments&.first)
        end
      end
      names
    end

    # The columns that Rails fills from the record of a belongs_to, each with
    # the first path that may give the association nil or a record with no
    # row. The writer takes both, and the key of the object is nil from then
    # on, though the database never holds a nil there. A write of the column
    # itself says nothing: the type of its writer refuses the nil.
    #: (Hash[String, String], Array[Facts::Model], ?apart: Hash[String, Set[String]]) -> Hash[String, String]
    def self.emptied(texts, models, apart: {})
      open = models.flat_map do |model|
        model.associations.filter_map do |one|
          next unless one.macro == "belongs_to"

          columns = [*one.foreign_key]
          columns += type_columns(model, one) if one.polymorphic
          [[one.name, "#{one.name}_attributes"], columns.map { "#{model.name}##{_1}" }] #: [Array[String], Array[String]]
        end
      end
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        break if open.empty?
        next unless text.match?(WRITES)

        names = names_in(text, apart)
        gone, open = open.partition { |keys, _| names.include?(nil) || keys.any? { names.include?(_1) } }
        gone.each { |_, columns| columns.each { found[_1] ||= path } }
      end
      found
    end

    # The column with the name of the class. The facts do not hold a name of
    # its own (`foreign_type:`), so without the usual one any column counts.
    #: (Facts::Model, Facts::Association) -> Array[String]
    def self.type_columns(model, association)
      columns = model.attributes.map(&:name)
      usual = "#{association.name}_type"
      columns.include?(usual) ? [usual] : columns
    end

    #: (Hash[String, String], Array[Facts::Model], ?unknown: bool, ?targets: Hash[String, String], ?apart: Hash[String, Set[String]]) -> Hash[String, String]
    def self.found(texts, models, unknown: true, targets: {}, apart: {})
      pending = {} #: Hash[String, Array[String]]
      models.each do |model|
        model.associations.each do |association|
          next if association.collection || association.model.nil?

          keys = [association.name, "#{association.name}_attributes"]
          if association.macro == "belongs_to"
            foreign = association.foreign_key
            keys.concat(foreign.is_a?(Array) ? foreign : [foreign])
          end
          keys.concat(model.aliases.filter_map { |name, column| name if keys.include?(column) })
          pending["#{model.name}##{association.name}"] = keys
        end
      end
      found = {} #: Hash[String, String]
      texts.each do |path, text|
        break if pending.empty?
        next unless text.match?(WRITES)

        names = names_in(text, apart)
        pending.delete_if do |subject, keys|
          next false unless (unknown && names.include?(nil)) || keys.any? { names.include?(_1) }

          # An id change alone can lose the target, but cannot put a
          # newly built record into the cache. Keep looking for that.
          found[subject] ||= path
          next false unless (unknown && names.include?(nil)) || names.include?(keys.fetch(0)) || names.include?(keys.fetch(1))

          targets[subject] = path
          true
        end
      end
      found
    end
  end
end
