# frozen_string_literal: true

# A constant that appears to name the top-level class tests for Integer instead.
CASES = %w[String Array Hash Float Symbol].flat_map do |name|
  ["prepend Tones", "include Tones", "const_set(:#{name}, Integer)", "const_set('#{name}', ::Integer)", "after", "plain", "qualified"].map do |change|
    given = change == "plain" ? "'\"paper\"'" : "'19'"
    test = { "plain" => "String", "qualified" => "::Integer" }.fetch(change, name)
    source = <<~CODE
      require "json"
      #{"module Tones; #{name} = Integer; end" if change.include?("Tones")}
      class Q
        #{change == "qualified" ? "const_set(:#{name}, Integer)" : change unless %w[plain after].include?(change)}
        def get
          v = JSON.parse(#{given})
          case v
          when #{test} then v
          end
        end
      end
      #{"Q.const_set(:#{name}, Integer)" if change == "after"}
    CODE
    ["#{name} with #{change}", source, "Q.new.get"]
  end
end
