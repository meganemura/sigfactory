# frozen_string_literal: true

require "fileutils"
require "json"
require "open3"
require "rbconfig"
require "tmpdir"

bin = File.expand_path("../../../bin", __dir__)
Dir.mktmpdir do |root|
  Dir.chdir(root) do
    FileUtils.mkdir_p(%w[app sig/hand sig/sigfactory])
    File.write("Steepfile", "target :app do\n  check 'app'\n  signature 'sig'\nend\n")
    File.write("app/item.rb", <<~RUBY)
      class Item
        def price = 1
        def self.price = "one"
        def label = "item"
      end
    RUBY
    original = <<~RBS
      # 値段
      class Item
        def price: () -> Integer
        def self.price: () -> String
        def label: () -> String
      end
    RBS
    generated = "sig/sigfactory/item.rbs"
    File.write(generated, original)
    edits = ["price: () -> Integer", "price: () -> String", "self.price: () -> String",
             "self.price: () -> Integer", "label: () -> String", "label: () -> Integer"]
    IO.popen([RbConfig.ruby, "#{bin}/check-hand-watch"], "r+") do |worker|
      statuses = edits.map.with_index do |member, index|
        if index == 4
          before = File.mtime(generated)
          File.write(generated, original.sub("値段", "名前"))
          File.utime(before, before, generated)
        end
        File.write("sig/hand/item.rbs", "class Item\n  def #{member}\nend\n")
        worker.puts "check"
        actual = JSON.parse(worker.gets || abort("worker stopped"))
        out, err, status = Open3.capture3(RbConfig.ruby, "#{bin}/check-hand")
        expected = { "stdout" => out, "stderr" => err, "status" => status.exitstatus }
        abort "mismatch at #{member}" unless actual == expected
        status.exitstatus
      end
      worker.puts "quit"
      abort "unexpected statuses: #{statuses.inspect}" unless statuses == [0, 1, 0, 1, 0, 1]
      puts "Six matches across owner, method, type and generated signature edits."
    end
  end
end
