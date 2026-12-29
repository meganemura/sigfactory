# frozen_string_literal: true

require "sigfactory"
require "json"
require "digest"

abort "Disposable test-only trace required" unless Dir.pwd == "/runbox/templatetrace" &&
  ENV["SIGFACTORY_ALLOW_BOOT"] == "1" && ENV["RAILS_ENV"] == "test"

# Record only the first ambiguous template origin per source in this
# generation. Do not change the answer or collect application values.
seen = {}
File.open("../template-trace.jsonl", File::WRONLY | File::CREAT | File::EXCL, 0600) do |io|
  io.sync = true
  trace = TracePoint.new(:return) do |event|
    next unless event.method_id == :templates && event.path.end_with?("/sigfactory/redefined.rb") &&
                event.return_value.nil?
    ctx = event.binding
    trees = ctx.local_variable_get(:trees)
    hits = trees.filter_map do |path, tree|
      next unless tree.slice.match?(Sigfactory::Redefined::TEMPLATES)
      [path, Digest::SHA256.hexdigest(tree.slice), tree.slice.lines.each_index.select { |i| tree.slice.lines[i].match?(Sigfactory::Redefined::TEMPLATES) }.map(&:succ)]
    end
    key = [event.lineno, hits]
    next if seen[key]
    seen[key] = true
    io.puts JSON.generate(line: event.lineno, count: trees.size, sites: hits)
  end
  status = trace.enable { Sigfactory::CLI.new(stdout: $stdout, stderr: $stderr).run(["rbs"]) }
  exit status
end
