# frozen_string_literal: true

# Lists and tables of classes and of objects: what may be another value than the text writes. For shop_groups.rb.
small = { "app/models/zlid.rb" => "class Zlid\n  def self.zbuild = :built\n  def self.ztakes?(value) = value == 1\n  def zname = \"lid\"\nend\n", "app/models/zpeg.rb" => "class Zpeg\n  def zname = \"peg\"\n  def zonly = 1\nend\n" }
page = ->(body) { { "app/services/zpage.rb" => "class Zpage\n#{body}end\n" } }
closer = ->(name, literal, extra = {}, more = "") { [name, small.merge(page["  ZLIST = #{literal}\n  ZCONTROL = [Zpeg].freeze\n#{more}  def zfirst = ZLIST.first\n  def zcontrol = ZCONTROL.first\n"]).merge(extra), "Zpage"] }
lib = ->(text) { { "config/initializers/zz.rb" => text } }
[
  ["reads", small.merge(page[<<~R]), "Zpage"],
    ZA = [Zlid, Zpeg].freeze
    ZB = [Zlid, Zpeg].freeze
    ZC = [Zlid, Zpeg].freeze
    ZD = [Zlid.new, Zpeg.new].freeze
    ZE = [Zlid.new, Zpeg.new].freeze
    ZF = { "a" => Zlid, "b" => Zpeg }.freeze
    ZG = { "a" => Zlid, "b" => Zpeg }.freeze
    ZH = { a: Zlid.new }.freeze
    ZI = [Timeout::Error, KeyError].freeze
    ZJ = [Set.new([1])].freeze
    ZK = [Order, Customer].freeze
    ZL = ZG.merge("c" => String).freeze
    ZM = [Class.new(Zlid)].freeze
    ZN = [Struct.new(:zz)].freeze
    ZO = [Zlid, nil].freeze
    ZP = [Object.new, Date.new(2026, 1, 1)].freeze
    ZQ = [Comparable, Zlid].freeze
    ZR = [Timeout::Error, KeyError].freeze
    def za = ZA.map(&:new)
    def zb = ZB.find { |each| each.respond_to?(:ztakes?) && each.ztakes?(1) }
    def zc = ZC.last.new
    def zd = ZD.map(&:zname)
    def ze = ZE.first
    def zf = ZF["a"].new
    def zf2 = ZF.fetch("b").new
    def zf3 = ZF.fetch("z", Order)
    def zf4 = ZF["z"]
    def zf5 = ZF.values
    def zf6 = ZF.sort_by { |name, _| name }
    def zf7 = ZF.map { |_, each| each }
    def zf8 = ZF.min_by { |name, _| name }
    def zg = ZG.key?("a")
    def zh = ZH[:a]
    def zi
      raise KeyError
    rescue *ZI => error
      error
    end
    def zj = ZJ.first
    def zk = ZK.map(&:new)
    def zk2 = ZK.first.where(status: "pending").to_a
    def zl = ZL.values
    def zm = ZM.first
    def zm2 = ZM.first.new
    def zn = ZN.first
    def zo = ZO.last
    def zp = ZP.last
    def zq = ZQ.first
    def zr = ZR.map(&:name)
    def zcase
      case Zpeg.new
      when *ZQ then 1
      else :odd
      end
    end
  R
  ["guarded calls", small.merge(page[<<~R]), "Zpage"],
    ZA = [Zlid, Zpeg].freeze
    ZB = [Zlid.new, Zpeg.new].freeze
    ZC = { "a" => Zlid, "b" => Zpeg }.freeze
    ZD = { lid: Zlid, peg: Zpeg }.freeze
    def za = ZA.select { |each| each.respond_to?(:ztakes?) }.map { |each| each.ztakes?(1) }
    def zb = ZB.map { |each| each.respond_to?(:zonly) ? each.zonly : 0 }
    def zc = ZC["a"].new.zname
    def zd = ZD.fetch(:peg).new.zonly
    def ze = ZD[:peg]&.new&.zname
    def zf = ZA.map { |each| each.try(:ztakes?, 1) }
  R
  closer["control", "[Zlid].freeze"],
  closer["made control", "[Zlid.new].freeze"],
  closer["second class in a module", "[Zlid].freeze", { "app/models/ztools.rb" => "module Ztools\n  class Zlid\n  end\nend\n" }],
  closer["second class in a spec", "[Zlid].freeze", { "spec/support/zlid.rb" => "class Zpage\n  class Zlid\n  end\nend\n" }],
  closer["second class by const_set", "[Zlid].freeze", lib["Rails.application.config.to_prepare { Zpage.const_set(\"Z\" + \"lid\", Class.new) if ENV[\"ZNONE\"] }\n"]],
  closer["class from a gem opened nearer", "[Error].freeze", { "app/services/zpage.rb" => "class Zpage < Zbase\n  ZLIST = [Error].freeze\n  def zfirst = ZLIST.first\nend\n", "app/services/zbase.rb" => "class Zbase\n  include Timeout::Zextra if ENV[\"ZNONE\"]\n  Error = Timeout::Error\nend\n" }],
  closer["new in singleton module late", "[Zlid.new]", lib["module Znew\n  def new(*) = :odd\nend\n"], "  def zgo = Zlid.extend(Znew)\n"],
  closer["new in superclass", "[Zkid.new]", { "app/models/zkid.rb" => "class Zkid < Ztop\nend\n", "app/models/ztop.rb" => "class Ztop\n  def self.new(*) = ENV[\"ZNONE\"] ? super : :odd\nend\n" }],
  closer["new aliased", "[Zkid.new]", { "app/models/zkid.rb" => "class Zkid\n  class << self\n    alias_method :new, :name\n  end\nend\n" }],
  closer["map new of a list", "[Zkid]", { "app/models/zkid.rb" => "class Zkid\n  def self.new(*) = :odd\nend\n" }, "  def zmade = ZLIST.map(&:new)\n  def zone = ZLIST.first.new\n"],
  closer["own freeze", "[Zkid.new.freeze]", { "app/models/zkid.rb" => "class Zkid\n  def freeze = :odd\nend\n" }],
  closer["pushed by singleton method", "[Zlid]", {}, "  def self.zadd(each) = ZLIST.push(each)\n  zadd(:odd)\n"],
  closer["read by a helper that adds", "[Zlid]", {}, "  def self.zall = ZLIST\n  zall.unshift(:odd)\n"],
  closer["constants.each", "[Zlid]", {}, "  constants.each { |name| const_get(name).unshift(:odd) if name.to_s == \"ZLI\" + \"ST\" }\n"],
  closer["ObjectSpace", "[Zlid]", {}, "  ObjectSpace.each_object(Array) { |each| each.unshift(:odd) if each == [Zlid] && !each.frozen? }\n"],
  closer["element's to_ary", "[Zkid.new].freeze", { "app/models/zkid.rb" => "class Zkid\n  def to_ary = [1, 2]\nend\n" }, "  def zpair = ZLIST.map { |one, two| two }\n  def zflat = ZLIST.flatten\n  def zsplat = [*ZLIST].first\n"],
  closer["element's own ==", "[Zkid.new].freeze", { "app/models/zkid.rb" => "class Zkid\n  def ==(other) = true\n  def hash = 1\n  def eql?(other) = true\nend\n" }, "  def zminus = (ZLIST - [1]).first\n  def zor = ([1] | ZLIST).first\n  def zand = (ZLIST & [1]).first\n"],
  closer["element's own coerce and +", "[Zkid.new].freeze", { "app/models/zkid.rb" => "class Zkid\n  def coerce(other) = [Zkid.new, self]\n  def +(other) = :odd\nend\n" }, "  def zsum = ZLIST.sum\n  def zmax = ZLIST.max\n"],
  closer["class method_missing", "[Zkid].freeze", { "app/models/zkid.rb" => "class Zkid\n  def self.method_missing(name, *) = name\n  def self.respond_to_missing?(*) = true\nend\n" }, "  def zany = ZLIST.first.zwhatever\n"],
  closer["class opened with name", "[Zkid].freeze", { "app/models/zkid.rb" => "class Zkid\n  def self.name = 7\n  def self.to_s = \"q\"\nend\n" }, "  def zname = ZLIST.first.name\n  def znames = ZLIST.map(&:name)\n"],
  closer["conditional write", "[Zlid].freeze", {}, "  ZTWO = [Zlid].freeze unless ENV[\"ZNONE\"]\n  ZTWO = [Zpeg].freeze if ENV[\"ZNONE\"]\n  def ztwo = ZTWO.first\n"],
  closer["class by condition of the environment", "[Zkid].freeze", { "app/models/zkid.rb" => "if Rails.env.test?\n  Zkid = Zpeg\nelse\n  class Zkid\n  end\nend\n" }],
  closer["same constant in two classes", "[Zlid].freeze", { "app/services/zother.rb" => "class Zother\n  ZLIST = [Zpeg.new, 1].freeze\nend\n" }],
  closer["subclass sees another", "[Zlid].freeze", { "app/services/zunder.rb" => "class Zunder < Zpage\n  ZLIST = [:odd].freeze\n  def zz = ZLIST.first\nend\n" }],
  closer["stub_const", "[Zlid].freeze", { "spec/zpage_spec.rb" => "RSpec.describe Zpage do\n  it { stub_const(\"Zpage::ZLIST\", [1]) }\nend\n" }],
  closer["class stubbed in a spec", "[Zlid].freeze", { "spec/zpage_spec.rb" => "RSpec.describe Zpage do\n  before { stub_const(\"Zlid\", 1) }\nend\n" }],
  closer["library class removed for another", "[Digest::SHA256].freeze", {}],
]
