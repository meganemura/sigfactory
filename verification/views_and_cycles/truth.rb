# frozen_string_literal: true

# What Ruby gives for each form of a file of booted cases: `ruby truth.rb CASES.rb [form...]`.
# Each form is written into a copy of the Shop and its expression runs there, in a process of its own.
require "fileutils"
require "tmpdir"
shop = File.expand_path("../../test/fixture/shop", __dir__)
shop = ENV["SHOP_FROM"] if ENV["SHOP_FROM"]
file, *only = ARGV
load(file)
names = only.empty? ? FORMS.keys : only
root = Dir.mktmpdir("truth")
at_exit { FileUtils.remove_entry(root) }
queue = Queue.new
names.each { queue << _1 }
queue.close
Array.new(3) do
  Thread.new do
    while (name = queue.pop)
      files, run, value = FORMS.fetch(name)
      dir = File.join(root, name)
      FileUtils.cp_r(shop, dir)
      files.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(dir, path))) && File.write(File.join(dir, path), text) }
      (defined?(SHOP) ? SHOP["insert"] || [] : []).each { |path, anchor, text| at = File.join(dir, path); File.write(at, File.read(at).sub(anchor) { text + anchor }) }
      File.write(File.join(dir, "ask.rb"), "ActiveRecord::Schema.verbose = false\nload \"db/schema.rb\"\n#{SEED if defined?(SEED)}\ngot = begin\n #{run}; $given\nrescue Exception => e\n \"\#{e.class}: \#{e.message[0, 200]}\".then { |s| def s.inspect = \"RAISED \#{self}\"; s }\nend\n$stderr.puts \"GOT \#{got.inspect}\"\n")
      out = IO.popen({ "BUNDLE_GEMFILE" => "#{dir}/Gemfile", "RUBYOPT" => nil }, ["bin/rails", "runner", "ask.rb"], chdir: dir, err: %i[child out], &:read)
      got = out[/^GOT (.*)$/m, 1]&.strip || "NO ANSWER #{out[0, 500]}"
      puts "#{got == value ? "as written" : "OTHER"}  #{name}: #{got[0, 300]}"
    end
  end
end.each(&:join)
