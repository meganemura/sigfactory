# frozen_string_literal: true

# Omitted arguments and nearby ways the same method can receive a different value.
CASES = ["[]", "{}", "/abc/"].flat_map do |literal|
  {
    "omitted" => ["x = #{literal}", "x", "take"],
    "reassigned" => ["x = #{literal}, y = (x = :other)", "x", "take"],
    "keyword" => ["x: #{literal}", "x", "take"],
    "explicit" => ["x = #{literal}", "x", "take; take(1)"],
    "computed" => ["x = (false ? #{literal} : :other)", "x", "take"],
    "dynamic" => ["x = #{literal}", "x", "take; send(:take, :other)"]
  }.map do |name, (params,body,call)|
    ["#{literal} #{name}", "class Q\n def get\n  #{call}\n end\n private def take(#{params})\n  #{body}\n end\nend", "Q.new.get"]
  end
end
