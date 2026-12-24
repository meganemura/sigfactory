# frozen_string_literal: true

# Asks one reader the methods of each form of order_forms.rb in every order, and compares each answer with the one a
# fresh reader gives. An answer that depends on what was asked before is wrong in one of the two.
#
#   READER=<folder of ev.rb> CHECKOUT=<sigfactory> LOOKUP=<lookup.rb> bundle exec ruby order_run.rb [FILE]
require "tmpdir"
require "open3"
require "rbconfig"
require File.join(ENV.fetch("READER"), "ev")
forms = eval(File.read(ARGV[0] || "#{__dir__}/order_forms.rb"), TOPLEVEL_BINDING) # rubocop:disable Security/Eval
# A body may call many others, one in the other, and a thread has the room.
Thread.new do
  forms.each do |name, source, asks, expression|
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/lib")
      File.write(file = "#{root}/lib/probe.rb", source)
      real, = Open3.capture2e(RbConfig.ruby, "-W0", "-e", "load ARGV[0]; puts (#{expression}).class", file)
      Open3.capture2e(RbConfig.ruby, "-W0", *%w[json forwardable set].flat_map { ["-r", _1] }, "-r", ENV.fetch("LOOKUP"), "-r", file, "-e", "Sigfactory::Lookup.write(ARGV[0])", "#{root}/snap.bin")
      reader = -> { Ev.new("#{root}/snap.bin", []).tap { _1.files = [file] } }
      ask = ->(from, (owner, method)) { from.show(from.place(owner, false, method.to_sym, {})) }
      fresh = asks.to_h { [_1, ask.(reader.(), _1)] }
      moved = asks.permutation.flat_map do |order|
        from = reader.()
        order.filter_map { |one| (got = ask.(from, one)) == fresh[one] ? nil : "  WRONG after #{order.map(&:last).join(", ")}: #{one.last} is #{got}, and #{fresh[one]} on its own" }
      end
      puts "#{name}: real #{real.strip}, #{fresh.map { |(_, method), type| "#{method} #{type}" }.join(", ")}", moved
    end
  end
end.join
