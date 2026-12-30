# frozen_string_literal: true

# The readers that Rails makes for the columns and the associations of each
# model, with the type written for each. TypeBreakdown counts no such place,
# since no text of the app defines one, so they are a count of their own.
# It reads the facts and the signatures alone. Shapes and concrete? are plan.rb's.
module HeldTypes
  class ModelPlaces
    # A record that may not be saved reads through an interface of its own,
    # where a column that no row holds yet can be nil.
    UNSAVED = "_Unsaved"
    RECORD = "_Record"

    # defined: the methods that a text of the app defines, as `Order#note`.
    def initialize(models, defined, shapes, concrete)
      @models = models
      @defined = defined
      @shapes = shapes
      @concrete = concrete
    end

    # sources: each list of declarations with who wrote it.
    def list(sources)
      @types = Hash.new { |all, key| all[key] = [] }
      @by = {}
      sources.each { |by, declarations| read(declarations, "", by) }
      @models.flat_map { |model| readers(model).uniq { _1[1] }.flat_map { |kind, name, column| rows(model.fetch("name"), kind, name, column) } }
    end

    private

    # Each reader with the column that decides whether its value was assigned
    # and not saved yet.
    def readers(model)
      %w[attributes virtual_attributes].flat_map { model.fetch(_1, []) }.map { ["column", _1.fetch("name"), _1.fetch("name")] } +
        model.fetch("aliases", {}).map { |name, column| ["column", name, column] } +
        model.fetch("associations", []).flat_map do |each|
          key = each["foreign_key"] if each["macro"] == "belongs_to"
          [["association", each.fetch("name"), key], (["association", each["ids"], nil] if each["ids"])].compact
        end
    end

    def rows(model, kind, name, column)
      return [] if @defined.include?("#{model}##{name}")

      own = (@types[[model, name]] + @types[["#{model}::#{RECORD}", name]]).uniq
      unsaved = @types[["#{model}::#{UNSAVED}", name]].uniq
      row = { "model" => model, "reader" => name, "column" => column, "group" => kind }
      return [row.merge(typed("#{kind} #{model}##{name}", own, model))] if unsaved.empty?

      [row.merge(typed("#{kind} #{model}##{name} saved", own, model), "state" => "saved"),
       row.merge(typed("#{kind} #{model}##{name} new", unsaved, "#{model}::#{UNSAVED}"), "state" => "new")]
    end

    def typed(id, types, owner)
      open = types.empty? || types.any? { !@concrete.(_1) }
      { "id" => id, "kind" => open ? "untyped" : "typed", "by" => @by.fetch(owner, "derived"), "type" => types.map(&:to_s).join(" || "), "shapes" => types.map { @shapes.of(_1) } }
    end

    def read(declarations, around, by)
      declarations.each do |decl|
        next unless decl.is_a?(RBS::AST::Declarations::Class) || decl.is_a?(RBS::AST::Declarations::Module) || decl.is_a?(RBS::AST::Declarations::Interface)

        name = decl.name.to_s.delete_prefix("::")
        name = "#{around}::#{name}" unless around.empty? || decl.name.absolute?
        read(decl.members, name, by) unless decl.is_a?(RBS::AST::Declarations::Interface)
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |member|
          next unless member.kind == :instance

          @by[name] = by
          @types[[name, member.name.to_s]].concat(member.overloads.map { _1.method_type.type.return_type })
        end
      end
    end
  end
end
