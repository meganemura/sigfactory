# frozen_string_literal: true

# Run with bundle exec ruby. Set SCARP_EXECUTABLE to the binary under
# test for both sides. Do not normalize paths, messages or exit codes.
require "tmpdir"
require "json"
require "open3"
require "fileutils"
require "rbconfig"

BIN = File.expand_path("../../../bin", __dir__)
SEED = Integer(ENV.fetch("SEED", "1661"))

def seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC)

def compare(worker, name, start = seconds)
  worker.puts "check"
  result = JSON.parse(worker.gets || abort("worker stopped at #{name}"))
  elapsed = seconds - start
  fresh = seconds
  out, err, status = Open3.capture3(RbConfig.ruby, "#{BIN}/check-hand")
  expected = { "status" => status.exitstatus, "stdout" => out, "stderr" => err }
  unless result == expected
    warn JSON.generate(expected: expected, actual: result)
    abort "Mismatch at #{name}, seed #{SEED}"
  end
  puts JSON.generate(edit: name, resident: elapsed, fresh: seconds - fresh, status: result.fetch("status"))
end

def draft(type)
  "class Cart\n  def size: () -> #{type}\n  def take: (Integer) -> bool\nend\n"
end

def replay
  FileUtils.mkdir_p(%w[app sig/sigfactory test sig/hand .sigfactory])
  steep = "target :app do\n  check 'app'\n  signature 'sig'\nend\n"
  File.write("Steepfile", steep)
  File.write("app/cart.rb", "class Cart < Base\n  def size = 1\nend\n")
  File.write("app/read.rb", "Cart.new.size + 1\n")
  File.write("test/run.rb", "Cart.new.take([1].sample)\n")
  generated = "sig/sigfactory/cart.rbs"
  File.write(generated, <<~RBS)
    class Base
    end
    class Extra
    end
    module Mix
    end
    class Cart < Base
      def size: () -> untyped
      def take: (Integer) -> bool
    end
  RBS
  hand = "sig/hand/cart.rbs"
  File.write(hand, draft("Integer"))
  edits = {
    add: -> { File.write("sig/hand/extra.rbs", "class Cart\n  def label: () -> String\nend\n") },
    remove: -> { File.unlink("sig/hand/extra.rbs") },
    broken: -> { File.write(hand, "class Cart\n def !@ invalid\n") },
    repair: -> { File.write(hand, draft("Integer")) },
    ruby_add: -> { File.write("app/other.rb", "Cart.new.size.no_such_method\n") },
    ruby_delete: -> { File.unlink("app/other.rb") },
    inherit: -> { File.write(generated, File.read(generated).sub("< Base", "< Extra")) },
    include: -> { File.write(hand, draft("String").sub("class Cart", "class Cart\n  include Mix")) },
    ruby_edit: -> { File.write("app/cart.rb", "class Cart < Extra\n  def size = 's'\nend\n") },
    steep: -> { File.write("Steepfile", steep.sub("check 'app'", "check 'app/cart.rb'")) },
    facts: -> { File.write(".sigfactory/facts.json", '{"libraries":{"loaded":[]}}') }
  }
  groups = [%i[add remove], %i[broken repair], %i[ruby_add ruby_delete], [:inherit], [:include], [:ruby_edit], [:steep], [:facts]]
  start = seconds
  IO.popen([RbConfig.ruby, "#{BIN}/check-hand-watch"], "r+") do |worker|
    worker.sync = true
    compare(worker, :first, start)
    compare(worker, :unchanged)
    File.write(hand, draft("String"))
    compare(worker, :return)
    groups.shuffle(random: Random.new(SEED)).flatten.each do |name|
      edits.fetch(name).call
      compare(worker, name)
    end
    worker.puts "quit"
  end
end

$stdout.sync = true
Dir.mktmpdir { |root| Dir.chdir(root) { replay } }
