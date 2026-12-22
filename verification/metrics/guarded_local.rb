# frozen_string_literal: true

require "json"
require "tmpdir"
require "open3"
require "fileutils"

# A checker observation, not an assertion that the gem emits these types.
cases = { plain: "", independent: " if guard", correlated: " if x" }
definitions = cases.map do |name, condition|
  <<~RUBY
    def #{name}(flag, guard)
      x = flag ? "old" : nil
      x ||= 1#{condition}
      x
    end
  RUBY
end
source = "class Q\n#{definitions.join("\n")}end\n"
mod = Module.new
mod.module_eval(source)
receiver = mod.const_get(:Q).new
Dir.mktmpdir do |dir|
  %w[lib sig].each { |path| FileUtils.mkdir_p(File.join(dir, path)) }
  File.write(File.join(dir, "lib/q.rb"), source)
  signatures = cases.keys.map { |name| "  def #{name}: (bool, bool) -> untyped" }
  File.write(File.join(dir, "sig/q.rbs"), "class Q\n#{signatures.join("\n")}\nend\n")
  File.write(File.join(dir, "Steepfile"), "target :app do\n  signature 'sig'\n  check 'lib'\nend\n")
  _, err, status = Open3.capture3("scarp", "check", "--format=json", "--calls", "--results",
                                 "--output=out.json", chdir: dir)
  raise err unless status.success?
  rows = JSON.parse(File.read(File.join(dir, "out.json"))).fetch("files")
  results = rows.find { |f| f["path"] == "lib/q.rb" }.fetch("results")
  cases.each_key do |name|
    result = results.select { |r| r.fetch("method_name") == name.to_s }
    raise "ambiguous result" unless result.one?
    types = result.first.fetch("body_type").delete("() ").split("|")
    actual = [true, false].repeated_permutation(2).map do |flag, guard|
      v = receiver.public_send(name, flag, guard)
      v.nil? ? "nil" : "::#{v.class}"
    end.uniq
    p name: name, reported: types, observed: actual, missing: actual - types
  end
end
