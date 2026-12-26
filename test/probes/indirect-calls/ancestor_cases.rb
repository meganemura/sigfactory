# frozen_string_literal: true

# Both lookups return M. The inherited body calls the override on Q.
CASES = %w[module class].product([true, false]).map do |kind, missing|
  parent = missing ? "Space::Missing" : "M"
  source = <<~RUBY
    #{kind} M
      def get = value
      def value = 1
    end

    #{missing ? "module Space; def self.const_missing(*) = M; end" : ""}

    class Q#{kind == "class" ? " < #{parent}" : ""}
      #{kind == "module" ? "include #{parent}" : ""}
      def value = "s"
    end
  RUBY
  ["#{kind} ancestor via #{parent}", source, "Q.new.get", "M#get"]
end.freeze
