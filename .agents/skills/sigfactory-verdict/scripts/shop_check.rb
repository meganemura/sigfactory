# frozen_string_literal: true

# What `sigfactory check` says of a few files in the fixture Shop, on two
# checkouts, for a change that moves no written type and so shows nothing in
# bin/probe: a refusal that comes or goes.
#
#   bundle exec ruby .agents/skills/sigfactory-verdict/scripts/shop_check.rb \
#     [--base CHECKOUT] [--config "Sigfactory.check_tests = true"] [--without PATH] CASE...
#
# Each CASE is a folder laid over a fresh copy of the Shop, with one question
# in it: a line that costs a type its ground costs it in the whole app, so
# two questions in one folder can hide each other. A folder needs a line that
# is refused on both sides, or a run that checked nothing looks like silence.
# --without leaves a part of the Shop out: app/services holds code that takes
# the types of a controller's variables away.
# The head is this checkout, and --base one that bin/worktree made.
#
# It says nothing of Ruby. Run the lines too, in the copy that --keep leaves.
# The Shop's bundle must be installed for each checkout. A folder takes half a
# minute for both, and the first of a new checkout two minutes.

require "fileutils"
require "open3"
require "optparse"
require "rbconfig"
require "tmpdir"

HEAD = File.expand_path("../../../..", __dir__)

# Runs in a process of its own for each checkout, whose code makes the copy.
def check(root, folder, dir, config, *without)
  $LOAD_PATH.unshift("#{root}/lib")
  %w[inputs workspace init].each { require "sigfactory/#{_1}" }
  require "#{root}/test/shop_facts"
  FileUtils.mkdir_p(dir)
  Dir.children(ShopFacts.dir).each { FileUtils.cp_r(File.join(ShopFacts.dir, _1), dir) unless ShopFacts::LEFT_OUT.include?(_1) }
  FileUtils.cp(ShopFacts.database, File.join(dir, "db/development.sqlite3"))
  # What the copy settled was settled without the files of the case.
  Dir[File.join(dir, ".sigfactory/cache/*.json")].each { FileUtils.rm_f(_1) unless File.basename(_1) == "libraries.json" }
  without.each { FileUtils.rm_r(File.join(dir, _1)) }
  FileUtils.cp_r("#{folder}/.", dir)
  File.write(File.join(dir, "config/sigfactory.rb"), "\n#{config}\n", mode: "a")
  exec({ "SIGFACTORY_ALLOW_BOOT" => "1" }, RbConfig.ruby, "-I#{root}/lib", "#{root}/exe/sigfactory", "check", "--no-baseline", chdir: dir)
end

check(*ARGV.drop(1)) if ARGV.first == "--in"

# A run that is cut off keeps the folders it finished.
$stdout.sync = true
options = { config: "Sigfactory.infer_types = true", without: [] }
folders = OptionParser.new do |parser|
  parser.on("--base CHECKOUT") { options[:base] = File.expand_path(_1) }
  parser.on("--config LINES") { options[:config] = _1 }
  parser.on("--without PATH") { options[:without] << _1 }
  parser.on("--keep DIR") { options[:keep] = File.expand_path(_1) }
end.parse(ARGV)
abort "name the folder of a case" if folders.empty?

folders.each do |folder|
  names = Dir.glob("**/*", base: folder).select { File.file?(File.join(folder, _1)) }
  said = { "head" => HEAD, "base" => options[:base] }.compact.map do |side, root|
    dir = options[:keep] ? File.join(options[:keep], "#{File.basename(folder)}-#{side}") : File.join(Dir.mktmpdir, "shop")
    abort "#{dir} exists" if File.exist?(dir)
    [side, Thread.new { Open3.capture2e(RbConfig.ruby, File.expand_path(__FILE__), "--in", root, File.expand_path(folder), dir, options[:config], *options[:without], chdir: root) }]
  end.to_h do |side, run|
    out, = run.value
    # A check that found something and a Ruby that could not start both exit
    # with 1, so what the command prints last says that it ran to its end.
    abort "#{folder} on #{side} did not finish:\n#{out.lines.last(15).join}" unless out.match?(/^sigfactory: types of \d+ places/)
    [side, out.lines(chomp: true).select { |line| names.any? { line.start_with?("#{_1}:") } }]
  end
  puts "== #{folder}"
  said.values.flatten.uniq.each do |line|
    sides = said.select { _2.include?(line) }.keys
    puts said.size == 1 ? line : "#{sides.size == 2 ? "both" : "#{sides.first} only"}  #{line}"
  end
  puts "nothing on any side: is a line that must be refused in it?" if said.values.all?(&:empty?)
end
