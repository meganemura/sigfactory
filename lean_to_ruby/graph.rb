# frozen_string_literal: true

require_relative "generate"

module LeanToRuby
  # Compile a closed graph of pure declarations. The caller supplies the
  # namespace to shorten, plus the kernel constructor and field layouts.
  class Graph
    def initialize(scope, layouts, declarations)
      @scope = scope + "."
      @layouts = layouts.to_h
      @constructors = {}
      @layouts.each do |type, variants|
        variants.each do |name, fields|
          constant = name.delete_prefix(@scope).delete_suffix(".mk").split(".").map { _1.sub(/\A./, &:upcase) }.join
          validate_constant!(constant)
          @constructors[name] = [constant, fields.map { "field_#{snake(_1)}" }, type]
        end
      end
      @decls = declarations.to_h { |n, ps, body, result| [n, [ps, body, result]] }
      @names = @decls.keys.to_h do |name|
        short = name.gsub(@scope, "").sub(/\A_private\..*?\.\d+\./, "").gsub("._at_.", "_at_")
        [name, snake(short.tr(".", "_"))]
      end
      raise Unsupported, "numbered parameter" if @names.values.any? { /\A_[1-9]\z/.match?(_1) }
      unique!(@names.values + %w[pair string_eq lambda singleton_method_added singleton_method_removed singleton_method_undefined])
      unique!(@constructors.values.map(&:first) + %w[Some None])
    end

    def generate(namespace)
      validate_constant!(namespace)
      @lines = ["# frozen_string_literal: true", "# Generated from Lean. Do not edit.", "", "module #{namespace}"]
      @depth = 1
      line "Some = ::Data.define(:value)"
      line "None = ::Data.define()"
      @constructors.each_value do |name, fields, _|
        unique!(fields)
        line "#{name} = ::Data.define(#{fields.map { ":" + _1 }.join(", ")})"
      end
      line "def self.pair(first, second)"
      indent { line "[first, second]" }
      line "end"
      line "def self.string_eq(left, right)"
      indent { line "left == right" }
      line "end"
      @decls.each do |name, (params, body)|
        @counter = 0
        @env = {}
        @lines << ""
        args = bind(params)
        line "def self.#{@names.fetch(name)}(#{args.join(", ")})"
        indent { code(body) }
        line "end"
      end
      (@lines << "end").join("\n") + "\n"
    end

    private

    def validate_constant!(name)
      raise Unsupported, name unless /\A[A-Z]\w*\z/.match?(name) && !%w[BEGIN END].include?(name)
    end

    def snake(s)
      id = s.gsub(/([a-z0-9])([A-Z])/, '\1_\2').downcase
      raise Unsupported, s unless /\A[a-z_]\w*\z/.match?(id)
      id
    end

    def unique!(names)
      raise Unsupported, "name collision" unless names.uniq.size == names.size
    end

    def line(s)
      @lines << ("  " * @depth + s)
    end

    def indent
      outer = @env
      @env = outer.dup
      @depth += 1
      yield
    ensure
      @depth -= 1
      @env = outer
    end

    def local(id, label = "")
      @counter += 1
      hint = label.split(".").first
      prefix = /\A[a-zA-Z]\w*\z/.match?(hint) ? snake(hint) : "v"
      @env[id] = "#{prefix}_#{@counter}"
    end

    def bind(params)
      params.map { |id, label, _| local(id, label) }
    end

    def args(ids)
      ids.map { |id| id.nil? || id == ["functionType"] ? "nil" : @env.fetch(id) }
    end

    def code(node)
      case node
      in ["return", id] then line @env.fetch(id)
      in ["let", id, label, value, rest]
        expr = rhs(value)
        line "#{local(id, label)} = #{expr}"
        code(rest)
      in [("join" | "fun"), id, params, body, rest]
        name = local(id, "block")
        indent do
          vars = bind(params)
          @depth -= 1
          line "#{name} = lambda do |#{vars.join(", ")}|"
          @depth += 1
          code(body)
        end
        line "end"
        code(rest)
      in ["jump", id, ids] then line "#{@env.fetch(id)}.call(#{args(ids).join(", ")})"
      in ["case", id, type, alternatives] then branches(@env.fetch(id), type, alternatives)
      else raise Unsupported, node.first
      end
    end

    def branches(value, type, alts)
      line "case #{value}"
      fallback = nil
      alts.each do |ctor, ps, body|
        if ctor.nil?
          fallback = body
          next
        end
        pattern, fields = variant(value, type, ctor)
        raise Unsupported, ctor unless fields.size == ps.size
        line "when #{pattern}"
        indent do
          bind(ps).zip(fields).each { |v, field| line "#{v} = #{field}" }
          code(body)
        end
      end
      line "else"
      indent { fallback ? code(fallback) : line('::Kernel.raise ::ArgumentError, "invalid constructor"') }
      line "end"
    end

    def variant(v, type, ctor)
      case [type, ctor]
      when ["Bool", "Bool.true"] then ["true", []]
      when ["Bool", "Bool.false"] then ["false", []]
      when ["Option", "Option.none"] then ["None", []]
      when ["Option", "Option.some"] then ["Some", ["#{v}.value"]]
      when ["List", "List.nil"] then ["->(xs) { xs.is_a?(::Array) && xs.empty? }", []]
      when ["List", "List.cons"] then ["->(xs) { xs.is_a?(::Array) && !xs.empty? }", ["#{v}.first", "#{v}.drop(1)"]]
      when ["Nat", "Nat.zero"] then ["0", []]
      when ["Nat", "Nat.succ"] then ["(1..)", ["#{v} - 1"]]
      when ["Prod", "Prod.mk"] then ["::Array", ["#{v}.fetch(0)", "#{v}.fetch(1)"]]
      else
        name, fields, owner = @constructors.fetch(ctor) { raise Unsupported, ctor }
        raise Unsupported, type unless type == owner
        [name, fields.map { "#{v}.#{_1}" }]
      end
    end

    def rhs(node)
      case node
      in ["nat", Integer => n] if n >= 0 then n.to_s
      in ["str", String => s] then s.dump
      in ["apply", f, ids] then "#{@env.fetch(f)}.call(#{args(ids).join(", ")})"
      in ["proj", "Decidable", 0, v] then @env.fetch(v)
      in ["proj", type, i, v]
        variants = @layouts.fetch(type)
        raise Unsupported, type unless variants.size == 1
        field = @constructors.fetch(variants.first.first)[1].fetch(i)
        "#{@env.fetch(v)}.#{field}"
      in ["call", fn, ids]
        values = args(ids)
        if @names.key?(fn)
          # Instantiating a type parameter with an arrow can change the
          # arity of a returned closure after type erasure.
          raise Unsupported, "function type argument" if ids.include?(["functionType"])
          missing = @decls.fetch(fn).first.size - ids.size
          raise Unsupported, fn if missing.negative?
          # A supplied operand may itself be a local named arg_1. Do not
          # shadow it with a parameter of the partially applied function.
          extra = []
          index = 0
          while extra.length < missing
            name = "arg_#{index}"
            extra << name unless @env.value?(name)
            index += 1
          end
          call = "self.#{@names.fetch(fn)}(#{(values + extra).join(", ")})"
          missing.zero? ? call : "->(#{extra.join(", ")}) { #{call} }"
        elsif @constructors.key?(fn)
          name, fields, = @constructors.fetch(fn)
          raise Unsupported, fn unless fields.size == ids.size
          "#{name}.new(#{values.join(", ")})"
        else
          primitive(fn, values)
        end
      else raise Unsupported, node.inspect
      end
    end

    def primitive(fn, values)
      case [fn, *values]
      in ["Bool.true"] then "true"
      in ["Bool.false"] then "false"
      in ["Option.none", "nil"] then "None.new"
      in ["Option.some", "nil", v] then "Some.new(#{v})"
      in ["List.nil", "nil"] | ["Array.mkEmpty", "nil", _] then "::Array.new"
      in ["List.cons", "nil", a, b] then "[#{a}] + #{b}"
      in ["List.lengthTR", "nil", a] then "#{a}.size"
      in ["List.reverse", "nil", a] then "#{a}.reverse"
      in ["List.appendTR", "nil", a, b] then "#{a} + #{b}"
      in ["Array.push", "nil", a, b] then "#{a} + [#{b}]"
      in ["Array.toList", "nil", a] then a
      in ["Prod.mk", "nil", "nil", a, b] then "pair(#{a}, #{b})"
      in ["Nat.sub", a, b] then "[#{a} - #{b}, 0].max"
      in ["Nat.div", a, b] then "#{b}.zero? ? 0 : #{a}.div(#{b})"
      in [("Nat.add" | "String.append"), a, b] then "#{a} + #{b}"
      in ["instDecidableEqString", a, b] then "string_eq(#{a}, #{b})"
      in ["Decidable.intro", "nil", b, "nil"] then b
      else raise Unsupported, [fn, values].inspect
      end
    end
  end
end
