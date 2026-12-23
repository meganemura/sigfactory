# Another writer of the variable runs between the write and the read.
i = lambda do |mid, more = "", rest = "", base: "", at: "initialize", run: "CASE.new(value)", read: "@x.name"|
  ["CASE##{at}", "class CASE#{base}\n  def #{at}(x)\n    @x = x\n    #{mid}\n    #{read}\n  end\n#{more.gsub(/^(?=.)/, "  ")}end\n#{rest}", run, nil]
end
A = " \n  include ActiveModel::API"
G = { at: "goCASE", run: "CASE.new.goCASE(value)" }
FORMS = {
  "I control" => i.("1"), "G control" => i.("1", **G),
  "I self reset" => i.("resetCASE", "def resetCASE = @x = Named.new\n"),
  "I reset by to_s" => i.("\"\#{self}\"", "def to_s\n  @x = Named.new\n  \"\"\nend\n"),
  "I attr_writer self" => i.("self.x = Named.new", "attr_writer :x\n"),
  "I attr_writer by a library" => i.("assign_attributes(x: Named.new)", "attr_accessor :x\n", base: A),
  "I def writer by a library" => i.("assign_attributes(x: Named.new)", "def x=(v)\n  @x = v\nend\n", base: A),
  "I hook reset by a library" => i.("valid?", "validate :chkCASE\ndef chkCASE = @x = Named.new\n", base: A),
  "I other object resets" => i.("CASEKit.new.fixCASE(self)", "attr_writer :x\n", "class CASEKit\n  def fixCASE(o) = o.x = Named.new\nend\n"),
  "I multi target" => i.("self.x, _ = Named.new, 1", "attr_writer :x\n"),
  "I for target" => i.("for self.x in [Named.new] do end", "attr_writer :x\n"),
  "I rescue target" => i.("begin\n      raise CASEErr\n    rescue => self.x\n    end", "attr_writer :x\n", "class CASEErr < StandardError\n  def name = \"a\"\nend\n"),
  "I or write" => i.("@x = nil\n    @x ||= Named.new"),
  "I hash default" => i.("Hash.new { |_, _| @x = Named.new }[1]"),
  "I comparison" => i.("[self] == [CASEOdd.new]", "def ==(_o)\n  @x = Named.new\n  true\nend\n", "class CASEOdd\nend\n"),
  "G self write" => i.("resetCASE", "def resetCASE = @x = Named.new\n", **G),
  "G attr_writer library" => i.("assign_attributes(x: Named.new)", "attr_accessor :x\n", base: A, **G),
  "G case equality" => i.("case 1\n    when self then 1\n    end", "def ===(_o)\n  goCASE(Named.new) unless @done\n  true\nend\n", at: "goCASE", run: "CASE.new.goCASE(value)"),
  "G splat to_a" => i.("[*self] unless @done", "def to_a\n  @done = true\n  goCASE(Named.new)\n  []\nend\n", **G),
  "G stale local" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end\n    y = @x", "", read: "y.name", **G),
  "G stale by and" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end\n    y = (@x && @x)", "", read: "y.name", **G),
  "G stale ternary" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end\n    y = @done ? @x : x", "", read: "y.name", **G),
  "G stale begin" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end\n    y = begin\n      @x\n    end", "", read: "y.name", **G),
  "G stale store in store" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end\n    @x = @x", "", **G),
  "G through a reader" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end", "attr_reader :x\n", read: "x().name", **G),
  "G helper reads" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end", "def lastCASE = @x.name\n", read: "lastCASE", **G),
  "G helper runs first" => i.("lastCASE", "def lastCASE\n  unless @done\n    @done = true\n    goCASE(Named.new)\n  end\n  @x.name\nend\n", read: "1", **G),
  "G helper given it" => i.("unless @done\n      @done = true\n      goCASE(Named.new)\n    end", "def lastCASE(v) = v.name\n", read: "lastCASE(@x)", **G),
  "G argument first" => i.("1", "def lastCASE(_o, v) = v.name\ndef selfgoCASE\n  return if @done\n  @done = true\n  goCASE(Named.new)\nend\n", read: "lastCASE(selfgoCASE, @x)", **G),
  "G argument first, receiver" => i.("1", "def selfgoCASE\n  return 1 if @done\n  @done = true\n  goCASE(Named.new)\n  1\nend\n", read: "(selfgoCASE; @x).name", **G),
  "G two way symbol key" => i.("{ self => 1 } unless @done", "def hash\n  @done = true\n  goCASE(Named.new)\n  1\nend\n", **G),
}
