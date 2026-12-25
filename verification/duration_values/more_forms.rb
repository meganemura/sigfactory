# frozen_string_literal: true

# A length of time that reaches a library's number by a way that names no writer, or none that the text spells.
one = ->(name, lines) { ["#{name}", { "app/services/qq.rb" => "require \"net/http\"\n\nclass Qq\n  def zget\n    http = Net::HTTP.new(\"a\")\n    #{lines.join("\n    ")}\n  end\n\n  def zspan = JSON.parse(\"1\") == 1 ? 1.hour : 2\nend\n" }, "Qq"] }
[
  one["control", ["http.open_timeout = 5", "http.open_timeout"]],
  one["start with an option", ["Net::HTTP.start(\"127.0.0.1\", 9, open_timeout: 1.hour) { |h| h } rescue nil", "h = Class.new(Net::HTTP) { def connect = self }.start(\"a\", 80, open_timeout: 1.hour)", "h.open_timeout"]],
  one["a computed name", ["%w[open read].each { |k| http.public_send(\"\#{k}_timeout=\", 1.hour) }", "http.open_timeout"]],
  one["a method object", ["http.method(:open_timeout=).call(1.hour)", "http.open_timeout"]],
  one["a proc of a symbol", [":open_timeout=.to_proc.call(http, 1.hour)", "http.open_timeout"]],
  one["the variable", ["http.instance_variable_set(:@open_timeout, 1.hour)", "http.open_timeout"]],
  one["tap", ["http.tap { _1.open_timeout = 1.hour }.open_timeout"]],
  one["max of two", ["http.open_timeout = [1.hour, 2].max", "http.open_timeout"]],
  one["a value that may be a number", ["http.open_timeout = zspan", "http.open_timeout"]],
  one["a hash of options", ["{ open_timeout: 1.hour }.each { |k, v| http.send(:\"\#{k}=\", v) }", "http.open_timeout"]]
]
