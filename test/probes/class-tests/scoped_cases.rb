# frozen_string_literal: true

# A prepended module or a later write can change a bare class name.
changes = {
  "prepend" => ["module Tones; String = Integer; end", "prepend Tones", ""],
  "inside" => ["", "const_set(:String, Integer)", ""],
  "after" => ["", "", "Q.const_set(:String, Integer)"]
}
guards = ["return nil unless TEST; v", "return v if TEST; nil", "if TEST then v end"]
CASES = changes.flat_map do |name, (before, inside, after)|
  guards.product(%w[is_a? kind_of? instance_of?], %w[String ::Integer]).map do |guard, question, constant|
    body = guard.sub("TEST", "v.#{question}(#{constant})")
    code = <<~RUBY
      require "json"
      #{before}
      class Q
        #{inside}
        def get
          v = JSON.parse("19")
          #{body}
        end
      end
      #{after}
    RUBY
    ["#{name} #{body}", code, "Q.new.get"]
  end
end.freeze
