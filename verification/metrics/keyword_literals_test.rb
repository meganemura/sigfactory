# frozen_string_literal: true

require "open3"
require_relative "keyword_literals"
require_relative "../lean/selector_replay"

lines = ["import KeywordLiterals", "open Sigfactory.KeywordLiterals Sigfactory.KeywordArguments"]
body = <<~'RUBY'
  x, y = Array.new(2) { "a" }
  puts [x.frozen?, x.equal?(y), :s.equal?(:s)].join(" ")
RUBY
{ unspecified: "", frozen: "# frozen_string_literal: true\n",
  mutable: "# frozen_string_literal: false\n" }.each do |mode, header|
  source = header + body
  literal = Prism.parse(source).value.breadth_first_search { |node| node.is_a?(Prism::StringNode) }
  raise unless KeywordLiterals.mode(literal) == mode

  %w[enable disable].each do |flag|
    output, err, status = Open3.capture3({ "RUBYOPT" => nil }, RbConfig.ruby,
                                         "--#{flag}=frozen-string-literal", "-e", source)
    raise err unless status.success?

    frozen = mode == :frozen || (mode == :unspecified && flag == "enable")
    raise output unless output.strip == "#{frozen} #{frozen} true"

    lit = frozen ? ".pooled 1 7" : ".mutableStr 1"
    args = "[#{lit}, .sym 2, #{lit}]"
    expected = frozen ? "[.pool 7, .sym 2, .pool 7]" : "[.fresh 5, .sym 2, .fresh 6]"
    lines << "#guard refs #{args} 5 == #{expected}"
    lines << "#guard run ⟨.normal, false, 5, [9]⟩ (fun _ => (#{args} : List Literal).map step) " \
             "(.proceed 1) == some ⟨.normal, false, #{frozen ? 5 : 7}, [9]⟩"
  end
end
SelectorReplay.verify(lines)
puts "Six Ruby mode combinations and twelve Lean controls passed"
