# Quantify over all subexpressions that do not contribute a result.
# Each generated theorem is a row of the local check, conditional on dispatch.
class Certificate
  attr_reader :sites
  def initialize(rows)
    @rows = rows
    @sites = {}
    if rows.empty?
      @text = +"import Closure\nopen Sigfactory.CoreRuby TableClosure\ndef answers : Table := fun _ _ => False\n"
      return
    end
    @text = +"import Closure\nopen Sigfactory.CoreRuby TableClosure\n"
    @text << "def answers (m : String) (t : Ty) : Prop :=\n"
    rows.each do |name, type|
      raise unless /\A[a-z_]\w*[?!]?\z/.match?(name)
      @text << "  (m = #{name.dump} ∧ t = .#{TYPES.key(type)}) ∨\n"
    end
    @text << "  False\n"
  end

  def hole(kind = "Expr")
    id = "x#{@args.size}"
    @args << "(#{id} : #{kind})"
    id
  end

  def term(e)
    case e.fetch("tag")
    when "lit" then ["(.lit .#{e.fetch("ty")})", ".lit"]
    when "ivar_write"
      rhs, proof = term(e.fetch("rhs"))
      ["(.ivarWrite #{hole("String")} #{rhs})", "(.write #{proof})"]
    when "seq"
      items = e.fetch("exprs")
      return ["(.lit .nil)", ".lit"] if items.empty?

      body, proof = term(items.last)
      items.drop(1).each do
        body = "(.seq #{hole} #{body})"
        proof = "(.seq #{proof})"
      end
      [body, proof]
    when "branch"
      a, pa = term(e.fetch("then"))
      b, pb = term(e.fetch("else"))
      ["(.branch #{hole} #{a} #{b})", "(.branch #{pa} #{pb})"]
    when "ext"
      kind, site = e.fetch("hyps")
      raise unless %w[bool int str].include?(kind) && /\A\d+:\d+\z/.match?(site)
      @sites[site] = kind
      ["(.ext [#{kind.dump}, #{site.dump}] #{hole("Option Expr")} #{hole("List Expr")} none)", "(.ext (by simp [protocol]))"]
    when "call"
      name = e.fetch("name")
      @rows.fetch(name)
      raise if e["recv"]
      ["(.call none #{name.dump} #{hole("List Expr")} #{hole("Option Expr")})", "(.call (by simp [answers]))"]
    else raise "unsupported proof"
    end
  end

  def add(body, type)
    @args = []
    expr, proof = term(body)
    @text << "example #{@args.join(" ")} : Result answers protocol #{expr} #{type.dump} := emit (t := .#{TYPES.key(type)}) #{proof} rfl\n"
  end

  def write(path)
    law = +"def protocol (h : List String) (t : Ty) : Prop :=\n"
    sites.each { |site, kind| law << "  (h = [#{kind.dump}, #{site.dump}] ∧ t = .#{kind}) ∨\n" }
    law << "  False\n"
    law = "def protocol : Contracts := fun _ _ => False\n" if sites.empty?
    File.write(path, @text.sub("def answers", law + "def answers"))
  end
end
