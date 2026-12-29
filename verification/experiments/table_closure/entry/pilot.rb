# frozen_string_literal: true

require "prism"
require "rbs"

# A private pilot. Never require or evaluate the inspected application.
class EntryPilot
  TYPES = { int: "::Integer", str: "::String", sym: "::Symbol", bool: "bool", nil: "nil" }.freeze
  Definition = Data.define(:owner, :name, :params, :visibility)
  Site = Data.define(:owner, :node)

  def initialize
    @definitions = []
    @defined = Hash.new(0)
    @calls = Hash.new { |h, k| h[k] = [] }
    @mentions = {}
    @computed = 0
  end

  def scan(node, owner = nil, in_method = false)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      raw = node.constant_path.slice
      path = raw.start_with?("::") ? raw.delete_prefix("::") : [owner, raw].compact.join("::")
      visibility = :public
      body = node.body.is_a?(Prism::StatementsNode) ? node.body.body : [node.body].compact
      body.each do |stmt|
        if stmt.is_a?(Prism::CallNode) && !stmt.receiver && !stmt.arguments && %i[private protected public].include?(stmt.name)
          visibility = stmt.name
        end
        next unless node.is_a?(Prism::ClassNode) && stmt.is_a?(Prism::DefNode) && !stmt.receiver
        params = stmt.parameters
        next unless params && !params.requireds.empty? && params.requireds.all?(Prism::RequiredParameterNode)
        next if params.block || params.rest || params.keyword_rest || params.posts.any? || params.keywords.any? || params.optionals.any?
        @definitions << Definition.new(path, stmt.name, params.requireds.map(&:name), visibility)
      end
      node.compact_child_nodes.each { scan(_1, path, false) }
      return
    when Prism::DefNode
      @defined[node.name] += 1
      in_method = !node.receiver
    when Prism::SingletonClassNode
      owner = nil
      in_method = false
    when Prism::BlockNode
      in_method = false
    when Prism::CallNode
      if %i[send __send__ method instance_method].include?(node.name)
        target = node.arguments&.arguments&.first
        @computed += 1 unless target.is_a?(Prism::StringNode) || target.is_a?(Prism::SymbolNode)
      end
      @calls[node.name] << Site.new(in_method ? owner : nil, node)
    when Prism::StringNode, Prism::SymbolNode
      @mentions[node.unescaped] = true
    end
    node.compact_child_nodes.each { scan(_1, owner, in_method) }
  end

  def primitive(node)
    case node
    when Prism::IntegerNode then :int
    when Prism::StringNode then :str
    when Prism::SymbolNode then :sym
    when Prism::TrueNode, Prism::FalseNode then :bool
    when Prism::NilNode then :nil
    end
  end

  def reject_reason(defn)
    name = defn.name
    return :shape if name == :initialize || !name.to_s.match?(/\A[a-z_]\w*[!?]?\z/) || !defn.owner.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
    return :collisions unless @defined[name] == 1
    return :mentioned if @mentions.key?(name.to_s)
    sites = @calls[name]
    return :no_call if sites.empty?
    sites.each do |site|
      call = site.node
      return :dispatch if site.owner != defn.owner || (call.receiver && !call.receiver.is_a?(Prism::SelfNode))
      args = call.arguments&.arguments || []
      return :shape if call.block || call.safe_navigation? || args.size != defn.params.size
      return :shape if args.any? { |a| [Prism::SplatNode, Prism::ForwardingArgumentsNode, Prism::KeywordHashNode].include?(a.class) }
    end
    nil
  end

  def run(root, output)
    files = Dir.glob("#{root}/app/**/*.rb").sort
    raise "No input" if files.empty?
    files.each do |file|
      parsed = Prism.parse_file(file)
      raise "Cannot parse source" unless parsed.success? && !parsed.data_loc
      scan(parsed.value)
    end
    rejected = Hash.new(0)
    emitted = []
    @definitions.each do |defn|
      reason = reject_reason(defn)
      if reason
        rejected[reason] += defn.params.size
        next
      end
      unless defn.visibility == :private
        rejected[:not_private] += defn.params.size
        next
      end
      cells = @calls.fetch(defn.name).map { |site| site.node.arguments.arguments.map { primitive(_1) } }
      columns = cells.transpose.map { |kinds| kinds.uniq.one? ? kinds.first : nil }
      rejected[:unknown_or_mixed] += columns.count(nil)
      if @computed.positive?
        rejected[:computed_calls] += columns.compact.size
      elsif columns.any?
        emitted << [defn, columns, cells]
      end
    end
    total = @definitions.sum { _1.params.size }
    count = emitted.sum { |_, columns, _| columns.compact.size }
    raise "Lost slots" unless total == count + rejected.values.sum
    puts "#{File.basename(root)} #{count}/#{total} slots (#{@computed} computed names), #{emitted.size} methods, #{emitted.sum { _1.last.size }} sites; #{rejected}"
    write(output, emitted)
  end

  # Leave every other slot unknown. Signature fragments are private check
  # inputs. They do not change the application or the product's signatures.
  def write(output, emitted)
    owners = emitted.map { _1.first.owner }.uniq
    namespaces = owners.flat_map do |name|
      parts = name.split("::")
      (1...parts.length).map { parts.first(_1).join("::") }
    end
    rbs = (namespaces.uniq - owners).map { "module #{_1}\nend\n" }.join
    emitted.each do |d, columns, _|
      types = columns.map { |tag| tag ? TYPES.fetch(tag) : "untyped" }
      rbs << "class #{d.owner}\n  private def #{d.name}: (#{types.join(", ")}) -> untyped\nend\n"
    end
    File.write("#{output}.rbs", rbs)
    declarations = RBS::Parser.parse_signature(File.read("#{output}.rbs")).last
    actual = declarations.flat_map do |decl|
      decl.members.map do |member|
        pos = member.overloads.first.method_type.type.required_positionals
        [decl.name.to_s, member.name, pos.map { _1.type.to_s }]
      end
    end
    raise "Missing definition" unless actual.size == emitted.size

    lean = +"import Entry\nopen Sigfactory.CoreRuby TableClosure.Entry\n"
    keys = []
    emitted.zip(actual).each do |(d, columns, cells), (owner, name, spellings)|
      raise "Identity mismatch" unless [owner, name] == [d.owner, d.name]
      raise "Arity mismatch" unless spellings.size == columns.size
      holes = []
      rows = cells.map do |row|
        values = row.map do |tag|
          next ".lit .#{tag}" if tag
          holes << "x#{holes.length}"
          holes.last
        end
        "[#{values.join(", ")}]"
      end
      binders = holes.map { "(#{_1} : Expr)" }.join(" ")
      columns.each_with_index do |tag, index|
        spelling = spellings.fetch(index)
        raise "Type mismatch" unless spelling == (tag ? TYPES.fetch(tag) : "untyped")
        next unless tag
        lean << "example #{binders} : Advertised [#{rows.join(", ")}] #{index} #{spelling.dump} :=\n"
        lean << "  checked_calls (tag := .#{tag}) (by simp [Checked]) rfl\n"
        keys << [owner, name, d.params.fetch(index)].join("\t")
      end
    end
    File.write("#{output}.lean", lean)
    File.open("#{output}.tsv", "w") { |f| f.puts(keys) }
  end
end

if $PROGRAM_NAME == __FILE__
  dest = ARGV.shift
  Dir.mkdir(dest, 0700)
  ARGV.each { |root| EntryPilot.new.run(root, File.join(dest, File.basename(root))) }
end
