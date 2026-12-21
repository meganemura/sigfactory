# frozen_string_literal: true

require_relative "truthiness"

module VerifiedChanges
  # Expression results only. Neither the left operand nor a later read
  # inherits the result's truthiness.
  class FallbackLiterals
    def self.check(root)
      counts = Hash.new(0)
      code = +"import FallbackJoin\nopen Truthiness\n"
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |file|
        tree = Prism.parse_file(File.join(root, file))
        raise "parse failure in #{file}" unless tree.success?
        GeneratedConstructors.walk(tree.value) do |node, _|
          next unless node.is_a?(Prism::OrNode)
          rhs = node.right
          # All strings and integers have the same truthiness per tag.
          binder, value = case rhs
                  when Prism::StringNode, Prism::InterpolatedStringNode then ["(s : String)", ".text s"]
                  when Prism::IntegerNode then ["(n : Int)", ".number n"]
                  when Prism::TrueNode then ["", ".trueValue"]
                  else
                    counts[:unsupported] += 1
                    next
                  end
          code << "def positive#{counts.values.sum} (x : Value) #{binder} := positiveDefault x (#{value}) rfl\n"
          counts[rhs.type] += 1
        end
      end
      models = MethodInputs::MODELS + ["NilGuard", Truthiness::FLOW, "Truthiness", "FallbackJoin"]
      Constructor.verify(code, models: models)
      { app: File.basename(root), total: counts.values.sum, positive: counts.values.sum - counts[:unsupported],
        outcomes: counts }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::FallbackLiterals.check(_1) })
end
