# frozen_string_literal: true

# Materialize the generated default examples as one invented plain project.
# Only the closed vocabulary below may be interpolated as Ruby code.

root = ARGV.fetch(0)
Dir.mkdir(root)
Dir.mkdir(File.join(root, "lib"))
File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = \"sample\" }\n")
rows = STDIN.readlines(chomp: true).map { _1.split("\t").first(3) }
expected = ["[]", "{}", "/abc/", "[1]", "{a: 1}", "nil"].product(%w[true false], %w[true false])
abort "missing or unexpected example" unless rows.sort == expected.sort
File.open(File.join(root, "lib/sample.rb"), "w") do |out|
  rows.each_with_index do |(literal, keyword, mixed), index|
    parameter = keyword == "true" ? "x: #{literal}" : "x = #{literal}"
    argument = keyword == "true" ? "x: 1" : "1"
    out.puts "class Box#{index}", "  def read"
    out.puts "    pass#{index}(#{argument})" if mixed == "true"
    out.puts "    pass#{index}", "  end", "  private def pass#{index}(#{parameter})", "    x", "  end", "end"
  end
end
