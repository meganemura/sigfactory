# frozen_string_literal: true

# Callers of methods declared `-> self`: what type sigfactory gives each
# expression, beside the class of the value Ruby gives. The methods are
# declared by hand, so the word `self` is read by the checker as a caller
# reads it.
#
#   SIGFACTORY=<checkout> SIGFACTORY_CHECKER=scarp|steep ruby callers.rb FOLDER
require "fileutils"
require "open3"

CODE = <<~RUBY
  class Q
    def go = self
    def maybe(x) = x ? self : nil
    def +(_) = self
    def -@ = self
    def [](_) = self
    def call(*) = self
    def each
      yield 1
      self
    end
    def self.made = self
    def pair = [self, 1]
    def list = [self]
    def yields = yield(self)
    def run(&) = instance_eval(&)
    def =~(_) = self
    alias alias_go go
  end
  class Sub < Q
  end
RUBY
TYPES = <<~RBS
  class Q
    def go: () -> self
    def maybe: (untyped) -> self?
    def +: (untyped) -> self
    def -@: () -> self
    def []: (untyped) -> self
    def call: (*untyped) -> self
    def each: () { (Integer) -> void } -> self
    def self.made: () -> self
    def pair: () -> [self, Integer]
    def list: () -> Array[self]
    def yields: [X] () { (self) -> X } -> X
    def run: [X] () { () [self: self] -> X } -> X
    def =~: (untyped) -> self
    def alias_go: () -> self
  end
  class Sub < Q
  end
RBS
FORMS = <<~'RUBY'.lines(chomp: true).freeze
  [Sub.new].map(&:go)
  [Sub.new].map(&:itself)
  [Sub.new].each_with_object([]).map { |q, _| q.go }
  Sub.new.then(&:go)
  Sub.new.then { _1.go }
  Sub.new.tap(&:go)
  Sub.new.public_send(:go)
  Sub.new.method(:go).call
  Sub.new + 1
  -Sub.new
  Sub.new[1]
  Sub.new.(1)
  Sub.new&.go
  Sub.new.pair
  Sub.new.pair.first
  Sub.new.list
  Sub.new.list.first
  Sub.new.yields { |q| q }
  Sub.new.yields { |q| [q, self] }
  Sub.new.yields { self }
  Sub.new.yields(&:go)
  Sub.new.run { self }
  Sub.new.run { yields { |q| q } }
  Sub.new.run { [1].map { self } }
  Sub.new.run { list.map(&:go) }
  Sub.made
  Sub.made.new.go
  [Sub, Q].map(&:made)
  for i in Sub.new do i end
  [Sub.new.go, self]
  { a: Sub.new.go, b: itself }.values
  [[Sub.new, 1]].to_h { |q, n| [n, q.go] }
  [Sub.new].inject(&:+)
  [Sub.new].min_by(&:go)
  [Sub.new].group_by(&:go).keys
  Sub.new =~ 1
  Sub.new.alias_go
  Array.new(2) { Sub.new.go }
  Sub.new.go.then { |q| [q, self] }
  Sub.new.maybe(1)
  [Sub.new].filter_map { _1.maybe(1) }
  self.class.new.itself
  [self].map(&:itself)
  Sub.new.instance_eval { self }
  Sub.new.instance_exec(1) { |x| [x, self] }
  Sub.class_eval { self }
  Object.new.instance_eval { Sub.new.go }
RUBY

folder = File.expand_path(ARGV.fetch(0))
raise "#{folder} is there" if File.exist?(folder)

tree = ENV.fetch("SIGFACTORY")
FileUtils.mkdir_p(%w[lib sig config].map { File.join(folder, _1) })
{
  "x.gemspec" => "Gem::Specification.new { |s| s.name = \"x\"; s.version = \"1\"; s.summary = \"x\"; s.authors = [\"x\"]; s.files = [] }\n",
  "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
  "Steepfile" => "target(:lib) { signature \"sig\"; check \"lib\" }\n",
  "lib/q.rb" => CODE, "sig/q.rbs" => TYPES,
  "lib/z.rb" => "class Z\n#{FORMS.each_with_index.map { |form, at| "  def z#{at}\n    v = (#{form})\n    v\n  end\n" }.join}end\n",
}.each { |path, text| File.write(File.join(folder, path), text) }
said, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_GENERIC_TAIL" => "1" }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: folder)
warn said.lines.last(1).join
written = File.read(File.join(folder, "sig/sigfactory/z.rbs"))
%w[q z].each { load File.join(folder, "lib/#{_1}.rb") }
name = lambda do |value|
  case value
  when Array then "[#{value.map { name.call(_1) }.join(", ")}]"
  when Hash then "{#{value.map { |pair| pair.map { name.call(_1) }.join(" => ") }.join(", ")}}"
  when Module then "singleton(#{value})"
  else value.class.to_s
  end
end
FORMS.each_with_index do |form, at|
  puts format("%-54s %-46s %s", form, written[/def z#{at}: .*? -> untyped \} -> (.*)$/, 1], name.call(Z.new.public_send("z#{at}")))
end
