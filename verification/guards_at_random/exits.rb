# frozen_string_literal: true

# Bodies for questions.rb: each leaves where a safe call on @top gives a value (`@top&.to_s and return 0`), written in many ways, and
# @top is read after it. Ruby reads nil there. A body that starts with "return 0 unless @top" is a control.
calls = ["@top&.to_s", "@top&.size", "@top&.dup&.size", "@top&.dup.size", "(@top&.to_s)", "(@top)&.to_s", "@top.itself&.to_s", "@top&.size == 1", "1 == @top&.size", "@top&.sub(\"a\", \"b\")", "@top&.sub(\n\"a\", \"b\")", "@top&.dup\n.size",
         "@top&.then { |one| one }", "@top&.then do |one|\none\nend", "@top&.nil?.!", "(x = @top&.size)", "x = @top&.size", "x ||= @top&.size", "(begin\n@top&.size\nend)", "[@top&.size].first", "@top&.size.to_i.positive?", "!!@top&.size", "(1; @top&.size)",
         "(@top&.size || nil)", "(@top&.size or false)", "(@top&.size && true)", "(true && @top&.size)", "(@top&.size if true)", "(true ? @top&.size : nil)", "(@top&.size and x = 1)", "(x = nil; x || @top&.size)", "@top&.size&.then { nil }", "@top&.instance_variable_get(:@none)", "@top&.sub!(\"z\", \"\")", "@top&.frozen?"]
leaves = ["%s and return 0", "%s && (return 0)", "%s and (return 0)", "%s and\nreturn 0", "%s and begin\nreturn 0\nend", "%s and (@one = 1; return 0)", "%s and raise(\"x\")", "%s and Kernel.raise(\"x\")", "%s and stop", "%s and return 0 if true", "(%s and return 0) or @one = 1", "@one = (%s and return 0)", "[(%s and return 0)]",
          "%s and @one = 1 and return 0", "%s and nil and return 0", "true and %s and return 0", "%s and (true and return 0)", "%s and (true ? (return 0) : 1)", "%s and (return 0 if true)", "%s and (return 0 unless false)", "%s and (false or return 0)", "%s and loop { return 0 }", "%s and [1].each { return 0 }", "return 0 if %s and true", "return 0 if %s",
          "if %s then return 0 end", "%s ? (return 0) : 1", "unless %s\n@one = 1\nelse\nreturn 0\nend", "not(%s) or return 0", "!(%s) || (return 0)", "[1].each { %s and break }", "[1].each { %s and next }", "[1].each { %s and next\n@one = @top }\nreturn @one", "case\nwhen %s then return 0\nend", "while %s do return 0 end", "%s and throw(:none)", "%s and exit"]
bodies = calls.product(leaves).map { |call, leave| leave.gsub("%s") { call } }.reject { _1.include?("exit") && !_1.include?("size") }
bodies = bodies.each_slice(9).map(&:first) if ENV["FEW"]
(bodies.map { "@one = 1\n#{_1}" } + ["return 0 unless @top\n@one = 1", "return 0 if @top.nil?\n@one = 1"]).map { [_1.sub("and stop", "and raise(\"stop\")"), ""] }
