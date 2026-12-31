# frozen_string_literal: true

require "open3"

model = File.read(File.join(__dir__, "Preloads.lean")) + <<~LEAN
  open Preloads
  #eval show IO Unit from do
    for active in [false, true] do
      for moves in [false, true] do
        for replaces in [false, true] do
          let r : Run := ⟨active, moves, replaces⟩
          IO.println s!"{stays r} {arrayResult r}"
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: model, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
bits = [false, true]
cases = bits.product(bits, bits)
expected = cases.zip(log.lines.map(&:strip)).to_h
abort log unless log.lines.size == cases.size

# Keep the preloaded definitions in a different lexical scope from using.
def preload(moves, replaces)
  <<~RUBY
    module Patch
      refine Array do
        #{"def each(&block); OTHER.instance_exec(1, &block); end" if moves}
        #{"def compact; 'changed'; end" if replaces}
      end
    end
  RUBY
end

def checked(declaration, active)
  <<~RUBY
    #{declaration}
    #{"using ::Patch" if active}
    class Demo
      def run
        [1].each { @row = 1 }
        [nil, 1].compact
      end
    end
  RUBY
end

probe = <<~'RUBY'
  OTHER = Object.new
  demo = Demo.new
  result = demo.run
  writes = [demo, OTHER].map { |obj| obj.instance_variable_get(:@row) }
  abort "unexpected writes" unless [[1, nil], [nil, 1]].include?(writes)
  abort "unexpected result" unless [[1], "changed"].include?(result)
  puts "#{writes == [1, nil]} #{result == [1]}"
RUBY

declarations = ["", "module Other; module Patch; end; end", "module Patch; end"]
declarations.each do |declaration|
  cases.each do |active, moves, replaces|
    script = preload(moves, replaces) + checked(declaration, active) + probe
    output, run = Open3.capture2e(RbConfig.ruby, "--disable-gems", "-", stdin_data: script)
    want = expected.fetch([active, moves, replaces])
    abort "#{script}\nexpected #{want}, got #{output}" unless run.success? && output.strip == want
  end
end
puts "#{cases.size * declarations.size} runs agree"
