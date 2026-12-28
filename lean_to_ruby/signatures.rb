# frozen_string_literal: true

module LeanToRuby
  class Graph
    def signatures(namespace, aliases: {})
      validate_constant!(namespace)
      @aliases = aliases.dup
      @layouts.each_key { |name| @aliases[name] = "layout_" + snake(name.delete_prefix(@scope).tr(".", "_")) }
      unique!(@layouts.keys.map { @aliases.fetch(_1) } + ["option"])
      lines = ["module #{namespace}", "  class Some[out A] < ::Data", "    attr_reader value: A",
               "    def self.new: [T] (T) -> Some[T]", "  end", "  class None < ::Data",
               "    def self.new: () -> None", "  end", "  type option[A] = Some[A] | None"]
      @layouts.each do |name, ctors|
        names = ctors.map { @constructors.fetch(_1.first).first }
        lines << "  type #{@aliases.fetch(name)} = #{names.join(" | ")}"
        ctors.each do |ctor, _, types|
          constant, fields, = @constructors.fetch(ctor)
          lines << "  class #{constant} < ::Data"
          args = types.map { rbs(_1) }
          fields.zip(args).each { |field, t| lines << "    attr_reader #{field}: #{t}" }
          lines << "    def self.new: (#{args.join(", ")}) -> #{constant}"
          lines << "  end"
        end
      end
      lines << "  def self.pair: [A, B] (A, B) -> [A, B]"
      lines << "  def self.string_eq: (::String, ::String) -> bool"
      @decls.each do |name, (params, _, result)|
        @params = params
        @generics = {}
        args = params.map do |id, _, type|
          if type == "Type"
            @generics[id] = "T#{@generics.size}"
            "nil"
          else
            rbs(type)
          end
        end
        generic = @generics.empty? ? "" : "[#{@generics.values.join(", ")}] "
        lines << "  def self.#{@names.fetch(name)}: #{generic}(#{args.join(", ")}) -> #{rbs(result)}"
      end
      (lines << "end").join("\n") + "\n"
    end

    private

    def rbs(type, depth = 0)
      case type
      in ["String"] then "::String"
      in ["Nat"] then "::Integer"
      in ["Bool"] | ["Decidable", ["lcErased"]] then "bool"
      in ["Option", t] then "option[#{rbs(t, depth)}]"
      in [("List" | "Array"), t] then "::Array[#{rbs(t, depth)}]"
      in ["Prod", a, b] then "[#{rbs(a, depth)}, #{rbs(b, depth)}]"
      in ["parameter", id] then @generics.fetch(id)
      in ["bound", i]
        # Each enclosing arrow binds one more variable in its codomain.
        index = i - depth
        raise Unsupported, type.inspect unless @params && index.between?(0, @params.size - 1)
        @generics.fetch(@params.fetch(-index - 1).first) { raise Unsupported, type.inspect }
      in ["arrow", *, _]
        args = []
        while type.first == "arrow"
          args << rbs(type.fetch(1), depth)
          depth += 1
          type = type.fetch(2)
        end
        "^(#{args.join(", ")}) -> #{rbs(type, depth)}"
      in [name] then @aliases.fetch(name) { raise Unsupported, name }
      else raise Unsupported, type.inspect
      end
    end
  end
end
