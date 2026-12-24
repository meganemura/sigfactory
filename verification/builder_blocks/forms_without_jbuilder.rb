# frozen_string_literal: true

# The same shapes without Jbuilder, to run on a checkout with no rule about it.
direct = ->(call) { { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    #{call}\n    nil\n  end\n\n  private\n\n  def note(zx)\n    $zseen << zx\n    nil\n  end\nend\n", "config/initializers/zjb.rb" => "module Zmap\n  def map = block_given? && first == \"a\" ? super { yield 7 } : super\nend\nArray.prepend(Zmap)\n" } }
[ ["Array#map replaced, called direct", direct["[\"a\"].map { |zx| note(zx) }"], "Zprobe.new.run"],
  ["block param with default", { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    [\"a\"].each { |zx, zi = 3| $zseen << zi; (zi.zbad rescue nil) }\n  end\nend\n" }, "Zprobe.new.run"],
  ["enumerator handed to a map", { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    zw = [\"a\"].each_with_index\n    zw.map { |zx| $zseen << zx; zx.upcase }\n  end\nend\n" }, "Zprobe.new.run"],
  ["def on one builder", { "app/services/zprobe.rb" => "class Zprobe\n  def run\n    json = Jbuilder.new\n    def json.zlines(list) = yield(7)\n    json.zlines([\"a\"]) { |zx| $zseen << zx }\n  end\nend\n" }, "Zprobe.new.run"] ]
