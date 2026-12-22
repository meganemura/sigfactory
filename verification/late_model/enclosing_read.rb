# frozen_string_literal: true

# ruby PATH checks all runtime results. bin/probe PATH checks inferred RBS.
# The enclosing call runs after its argument's guard but before the final read.
CASES = {
  parent: 'clear(uri, uri.host || (return "x"))',
  modifier: 'clear(uri, (return "x" unless uri.host))',
  ordinary: 'return "x" unless uri.host; clear(uri)',
  renamed: 'return "x" unless uri.host; if flag; clear(uri); raise; end',
  second: 'return "x" unless uri.host; if flag; clear(uri); raise; end; return "x" unless uri.host',
  clean: 'return "x" unless uri.host'
}.map do |name, body|
  source = <<~SRC
    require "uri"
    class Box
      #{name == :renamed || name == :second ? "alias raise itself" : ""}
      def go(flag = true)
        uri = URI.parse("http://a.b")
        #{body}
        uri.host
      end
      def clear(uri, *args) = uri.host = nil
    end
  SRC
  [name.to_s, source, "Box.new.go", "Box#go"]
end

if $PROGRAM_NAME == __FILE__
  CASES.each do |name, source, expression, _|
    pid = fork do
      eval(source)
      actual = eval(expression)
      expected = { "second" => "x", "clean" => "a.b" }[name]
      abort name unless actual == expected
      p [name, actual]
    end
    abort name unless Process.wait2(pid).last.success?
  end
end
