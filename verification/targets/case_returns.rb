# frozen_string_literal: true

require "prism"
require "json"
require_relative "string_returns"

# Extract only the syntax covered by CaseReturns. Unknown selectors and
# tests may contain nonlocal exits, so even a literal tail is insufficient.
module CaseReturns
  module_function

  def test?(node)
    return true if node.is_a?(Prism::StringNode)
    return false unless node.is_a?(Prism::RangeNode)

    node.left.is_a?(Prism::IntegerNode) &&
      (node.right.is_a?(Prism::IntegerNode) || node.right&.slice == "Float::INFINITY")
  end

  def literal(statements)
    return unless statements&.body&.one?

    value = statements.body.first
    return unless value.is_a?(Prism::StringNode)
    return unless value.unescaped.match?(/\A[a-zA-Z0-9_ -]*\z/)

    value.unescaped
  end

  def extract(method)
    return if method.receiver || method.parameters || !method.body.is_a?(Prism::StatementsNode)
    return unless method.body.body.one?

    node = method.body.body.first
    return StringReturns.extract(node) unless node.is_a?(Prism::CaseNode)
    return unless node.else_clause
    selector = node.predicate
    return unless StringReturns.read?(selector)

    arms = node.conditions.map do |arm|
      return unless arm.conditions.all? { test?(_1) }

      literal(arm.statements)
    end
    fallback = literal(node.else_clause.statements)
    { arms: arms, fallback: fallback } if fallback && !arms.include?(nil)
  end

  def scan(files)
    found = {}
    files.each do |path, text|
      result = Prism.parse(text)
      raise "invalid Ruby #{path}" unless result.success?

      result.value.statements.body.grep(Prism::ClassNode).each do |klass|
        next unless klass.constant_path.is_a?(Prism::ConstantReadNode)
        next unless klass.body.is_a?(Prism::StatementsNode)

        klass.body.body.grep(Prism::DefNode).each do |method|
          next if method.receiver
          next unless method.name.to_s.match?(/\A[a-zA-Z_]\w*[!?]?\z/) && klass.name.to_s.ascii_only?

          key = "#{klass.name}##{method.name}"
          data = extract(method)
          found[key] = if !found.key?(key) && data
                         data.merge(source: "#{path}:#{method.location.start_line}")
                       end
        end
      end
    end
    found.compact
  end

  def read(app)
    files = Dir.glob("{app,lib}/**/*.rb", File::FNM_DOTMATCH, base: app).sort
    scan(files.to_h { |path| [path, File.binread(File.join(app, path))] })
  end

  def decision(rows, key)
    owner, name = key.split("#")
    found = rows.select { _1["owner"] == "::#{owner}" && _1["name"] == name && _1["singleton"] == false }
    return unless found.one? && found.first["type"] == "::String" && found.first["reason"].nil?

    found.first.fetch("type")
  end

  def candidates(app, trace, all)
    rounds = trace.fetch("rounds")
    return {} unless rounds.fetch("equal") == true && rounds.key?("methods")

    comparisons = rounds.fetch("methods")
    raise "need two rounds" unless comparisons.size == 2

    saved = JSON.load_file(File.join(app, ".sigfactory/results.json")).fetch("methods")
    read(app).each_with_object({}) do |(key, data), checked|
      results = [*comparisons, saved].map { decision(_1, key) }
      next if results.include?(nil)
      raise "case signature mismatch for #{key}" unless all[key] == [["() ?{ (?) -> untyped } -> ::String"]]

      checked[key] = data.merge(results: results)
    end
  end

  def rule(data)
    return "JoinReturns" if data.key?(:join)

    data.key?(:arms) ? "CaseReturns" : "StringReturns"
  end

  def lean(cases, all)
    cases.map.with_index do |(key, data), i|
      model = "Sigfactory.#{rule(data)}"
      if data.key?(:join)
        expression = ".#{data.fetch(:join)}, #{data.fetch(:reached).to_json}, " \
                     "#{data.fetch(:declaration).to_json}, #{data.fetch(:events).to_json}"
        checks = "rfl rfl rfl rfl rfl rfl"
      elsif data.key?(:arms)
        arms = data.fetch(:arms).map { ".text #{_1.to_json}" }.join(", ")
        expression = "[#{arms}], .text #{data.fetch(:fallback).to_json}"
        checks = "rfl rfl rfl rfl"
      else
        expression = ".#{data.fetch(:context)}, [#{data.fetch(:chunks).join(', ')}]"
        checks = "rfl rfl rfl"
      end
      before, after, saved = data.fetch(:results).map { "(#{key.to_json}, #{_1.to_json})" }
      <<~LEAN
        def resultEvidence#{i} : #{model}.Evidence :=
          ⟨#{key.to_json}, #{expression},
            [#{before}, #{after}], #{saved}, [(#{key.to_json}, #{all.fetch(key).first.to_json})]⟩
        theorem verifiedResult#{i} : #{model}.Verified resultEvidence#{i} :=
          #{model}.verified _ #{checks}
        #print axioms verifiedResult#{i}
      LEAN
    end.join
  end
end
