# frozen_string_literal: true

# A delegation runs the string it is given as code, and the string spells
# neither the constant nor a method that writes one.
# SIGFACTORY_LITERAL_CONSTANTS=1 turns the types on that this attacks.
SHOP = { "write" => {
  "app/models/code_probe.rb" => "class CodeProbe\n  LIMIT = 90\n  def self.limit = LIMIT\nend\n",
  "app/models/coder.rb" => <<~SRC
    class Coder
      delegate :to_s, to: "CodeProbe.constants(false).each { |c| CodeProbe.public_send(CodeProbe.public_methods.grep(/onst_s/).first, c, :late) }", prefix: :put
      def self.run
        new.put_to_s
        CodeProbe.limit
      end
    end
  SRC
} }.freeze
CASES = [["a string of code in a delegation", nil, ":late", "CodeProbe.limit"]].freeze
