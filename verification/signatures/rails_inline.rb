# frozen_string_literal: true

# Inventory Rails inline signatures for review. Only read committed blobs.
# Equal syntax says nothing about dispatch, callees or the truth of a type.
require "open3"
require "set"
require "optparse"
require "rbs"
require_relative "../dependencies/tree_digest"

module RailsInline
  class Source
    attr_reader :rows

    def initialize(text, path, local_calls: false, constants: nil)
      @local_calls = local_calls
      tree = Prism.parse(text)
      raise ArgumentError, "#{path}: #{tree.errors.first.message}" unless tree.success?

      @path = path
      @text = text
      @encoding = tree.source.encoding
      @constants = constants
      index_constants(tree.value) if constants
      @rows = []
      @comments = tree.comments.to_h { |c| [c.location.start_line, c] }
      @types = @comments.filter_map do |line, c|
        type = c.slice[/\A#:\s+(.+)/, 1]
        [line, type.strip] if type
      end.to_h
      walk(tree.value, "", false, false, :public)
      @types.each { |line, type| @rows << {path:, line:, key: nil, visibility: :unattached, types: [type]} }
    end

    private

    # Index candidates by spelling within a file. Even an identical write
    # can run in a different scope or be followed by a mutation.
    def index_constants(root)
      root.breadth_first_search do |node|
        case node
        when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode
          name = node.respond_to?(:target) ? node.target.name : node.name
          id = [@path, name]
          entry = {line: node.location.start_line}
          (@constants[id] ||= []) << entry
          begin
            entry[:digest] = TreeDigest.of(node, @encoding)
          rescue TreeDigest::Unknown
            # Keep the location so the candidate remains visible.
          end
        end
        false
      end
    end

    def annotations(line)
      list = []
      while (comment = @comments[line -= 1]) && !comment.trailing? && @types.key?(line)
        list.unshift(@types.delete(line))
      end
      list
    end

    def record(node, key, visibility, types, kind)
      invalid = types.reject do |type|
        RBS::Parser.parse_method_type(type, require_eof: true)
      rescue RBS::ParsingError
        false
      end
      row = {path: @path, line: node.location.start_line, key:, visibility:, kind:, types:, invalid:}
      @rows << row
      row[:sends], row[:uses_super] = sends(node) if @local_calls && kind == :def
      if @constants && kind == :def && !types.empty?
        names = []
        node.breadth_first_search do |part|
          names << part.name if Prism::ConstantReadNode === part || Prism::ConstantPathNode === part
          false
        end
        row[:reads] = names.compact.uniq
      end
      row[:digest] = TreeDigest.of(node, @encoding) if kind == :def
    rescue TreeDigest::Unknown => e
      row[:reason] = e.message
    end

    # Keep super separate from a method named super. A block can change self, so these are candidates.
    def sends(node)
      stack = node.compact_child_nodes
      names = []
      uses_super = false
      until stack.empty?
        child = stack.pop
        next if Prism::DefNode === child || Prism::ClassNode === child || Prism::ModuleNode === child

        if Prism::SuperNode === child || Prism::ForwardingSuperNode === child
          uses_super = true
        elsif Prism::CallNode === child && (!child.receiver || Prism::SelfNode === child.receiver)
          names << child.name
        end
        stack.concat(child.compact_child_nodes)
      end
      [names.uniq, uses_super]
    end

    def statements(node, owner, eigen, hidden, access)
      node.body.each do |s|
        if Prism::CallNode === s && !s.receiver && %i[private protected public private_class_method public_class_method module_function].include?(s.name)
          if s.arguments
            arguments = s.arguments.arguments
            arguments = arguments.first.elements if arguments.one? && Prism::ArrayNode === arguments.first
            arguments.each do |arg|
              if Prism::SymbolNode === arg || Prism::StringNode === arg
                next if @dynamic || (eigen && s.name.to_s.end_with?("_class_method"))

                singleton = eigen || s.name.to_s.end_with?("_class_method")
                key = "#{owner}#{'::<<self' if singleton}##{arg.unescaped}"
                row = @rows.reverse_each.find { _1[:key] == key }
                next unless row && !%i[nodoc unknown].include?(row[:visibility])

                if s.name == :module_function
                  row[:key] = "#{owner}::<<self##{arg.unescaped}"
                  row[:visibility] = :public
                else
                  row[:visibility] = s.name.to_s.delete_suffix("_class_method").to_sym
                end
              else
                walk(arg, owner, eigen, hidden, s.name)
              end
            end
          else
            access = s.name
          end
        else
          walk(s, owner, eigen, hidden, access)
        end
      end
    end

    def constant_name(path)
      path.full_name
    rescue Prism::ConstantPathNode::DynamicPartsInConstantPathError
      nil
    end

    def walk(node, owner, eigen, hidden, access)
      return unless node

      line = node.location.start_line
      case node
      when Prism::ClassNode, Prism::ModuleNode
        # A path can include whitespace or a comment after ::.
        before = @dynamic
        path = constant_name(node.constant_path)
        @dynamic = true unless path
        path ||= node.constant_path.slice
        name = path.start_with?("::") ? path[2..] : [owner, path].reject(&:empty?).join("::")
        walk(node.body, name, false, hidden || nodoc?(line), :public)
        @dynamic = before
      when Prism::SingletonClassNode
        # A visibility directive can change access inside the body, but it
        # cannot turn a different object into the enclosing class.
        before = @dynamic
        @dynamic = true if eigen || !node.expression.is_a?(Prism::SelfNode)
        walk(node.body, owner, true, hidden || nodoc?(line), :public)
        @dynamic = before
      when Prism::StatementsNode
        statements(node, owner, eigen, hidden, access)
      when Prism::DefNode
        singleton = eigen || node.receiver || access == :module_function
        visibility = node.receiver || access == :module_function ? :public : access
        visibility = :private if access == :private_class_method || (!singleton && node.name == :initialize)
        visibility = :nodoc if hidden || nodoc?(line)
        visibility = :unknown if @dynamic || access == :unknown || owner.empty? || (node.receiver && (eigen || node.receiver.slice != "self"))
        record(node, "#{owner}#{'::<<self' if singleton}##{node.name}", visibility, annotations(line), :def)
      when Prism::BlockNode
        before = @dynamic
        @dynamic = true
        walk(node.body, owner, eigen, hidden, access)
        @dynamic = before
      else
        if Prism::CallNode === node && !node.receiver && %i[attr_reader attr_writer attr_accessor].include?(node.name)
          attribute(node, owner, eigen, hidden, access)
        end
        node.compact_child_nodes.each { walk(_1, owner, eigen, hidden, access) }
      end
    end

    def nodoc?(line) = @comments[line]&.slice&.include?(":nodoc:")

    def attribute(node, owner, eigen, hidden, access)
      line = node.location.end_line
      comment = @comments[line]
      return unless comment&.trailing? && @types.key?(line)
      return unless @text.byteslice(node.location.end_offset...comment.location.start_offset).strip.empty?

      arguments = node.arguments&.arguments
      return unless arguments && !arguments.empty? && arguments.all? { Prism::SymbolNode === _1 || Prism::StringNode === _1 }

      type, result = attribute_types(@types.delete(line))
      visibility = hidden ? :nodoc : access
      visibility = :unknown if @dynamic || owner.empty?
      arguments.each do |argument|
        key = "#{owner}#{'::<<self' if eigen}##{argument.unescaped}"
        record(node, key, visibility, ["() -> #{result}"], :reader) unless node.name == :attr_writer
        record(node, "#{key}=", visibility, ["(#{type}) -> #{result}"], :writer) unless node.name == :attr_reader
      end
    end

    # A trailing annotation is a type, not a method signature. Exclude
    # trailing documentation and group a union or intersection after ->.
    def attribute_types(text)
      type = RBS::Parser.parse_type(text, require_eof: true)
      return [text, text] unless type

      source = type.location.source
      grouped = RBS::Types::Union === type || RBS::Types::Intersection === type
      [source, grouped ? "(#{source})" : source]
    rescue RBS::ParsingError
      # Keep the original input for the invalid signature report.
      [text, text]
    end
  end
end

module RailsInline
  # Keep the path and owner together. A moved or repeated definition needs review.
  class Snapshot
    attr_reader :sha, :rows, :constants

    def initialize(repo, ref, paths: nil, local_calls: false, local_constants: false)
      @repo = repo
      @constants = {} if local_constants
      @sha = git("rev-parse", "--verify", "--end-of-options", "#{ref}^{commit}").strip
      @rows = []
      IO.popen(["git", "-C", repo, "cat-file", "--batch"], "r+b") do |io|
        git("ls-tree", "-rz", @sha).split("\0").each do |entry|
          meta, path = entry.split("\t", 2)
          next unless path.match?(%r{\A[^/]+/(lib|app)/.*\.rb\z})
          next if paths && !paths.include?(path)

          mode, kind, oid = meta.split
          next unless kind == "blob" && mode.start_with?("100")

          io.puts oid
          io.flush
          header = io.gets.split
          raise "Cannot read #{path}" unless header[1] == "blob"

          text = io.read(Integer(header.last)).force_encoding("UTF-8")
          raise "Invalid blob boundary" unless io.getc == "\n"
          next unless paths || text.match?(/#:\s/)

          @rows.concat(Source.new(text, path, local_calls:, constants: @constants).rows)
        end
      end
    end

    def git(*args)
      out, status = Open3.capture2("git", "-C", @repo, *args)
      raise "git #{args.first} failed" unless status.success?
      out
    end

    def inventory = rows.reject { _1[:types].empty? }

    def self.index(rows) = rows.group_by { |r| [r[:path], r[:key]] }

    def self.compare(row, index)
      return :unresolved unless row[:key]
      return :unresolved if row[:visibility] == :unknown
      return :attribute unless row[:kind] == :def
      candidates = index.fetch([row[:path], row[:key]], [])
      return :absent if candidates.empty?
      return :ambiguous unless candidates.one?

      other = candidates.first
      return :visibility if row[:visibility] != other[:visibility]
      return :unknown unless row[:digest] && other[:digest]

      row[:digest] == other[:digest] ? :same : :changed
    end
  end

  # Walk only through matching definitions. Report the shortest distance
  # to each candidate and stop at the first uncertain edge on each path.
  def self.local_calls(row, source, target)
    path = row.fetch(:path)
    owner = row.fetch(:key).split("#", 2).first
    return [{key: row[:key], depth: 0, status: :ambiguous}] unless source.fetch([path, row[:key]]).one?

    seen = Set[row[:key]]
    queue = [[row, 0]]
    result = []
    until queue.empty?
      caller, depth = queue.shift
      result << {key: caller.fetch(:key), depth: depth + 1, status: :super} if caller[:uses_super]
      caller.fetch(:sends).each do |name|
        key = "#{owner}##{name}"
        next unless seen.add?(key)

        id = [path, key]
        candidates = source.fetch(id, [])
        next if candidates.empty? && !target.key?(id)

        status = case candidates.size
        when 0 then :target_only
        when 1 then Snapshot.compare(candidates.first, target)
        else :ambiguous
        end
        result << {key:, depth: depth + 1, status:}
        queue << [candidates.first, depth + 1] if status == :same
      end
    end
    result
  end

  def self.local_constants(row, source, target)
    row.fetch(:reads).filter_map do |name|
      key = [row.fetch(:path), name]
      before = source.fetch(key, [])
      after = target.fetch(key, [])
      next if before.empty? && after.empty?

      status = if before.size > 1 || after.size > 1
        :ambiguous
      elsif before.empty?
        :target_only
      elsif after.empty?
        :source_only
      elsif !before.first[:digest] || !after.first[:digest]
        :unknown
      elsif before.first[:digest] == after.first[:digest]
        :same_syntax
      else
        :changed
      end
      {name:, status:, source_lines: before.map { _1[:line] }.sort, target_lines: after.map { _1[:line] }.sort}
    end
  end

  # Compare complete groups so a repeated key cannot overwrite an earlier def.
  def self.changes(previous, current)
    group = lambda do |rows|
      Snapshot.index(rows).transform_values do |definitions|
        definitions.map { _1.slice(:visibility, :kind, :types, :contracts, :receivers, :digest) }
      end
    end
    before = group.call(previous)
    after = group.call(current)
    (before.keys | after.keys).filter_map do |key|
      next if before[key] == after[key]

      status = if !before.key?(key)
        :added
      elsif !after.key?(key)
        :removed
      else
        :changed
      end
      {path: key.first, key: key.last, status:, before: before[key], after: after[key]}
    end
  end

  def self.contracts
    files = Dir[File.expand_path("../../lib/sigfactory/contracts/*/*.json", __dir__)]
    members = files.flat_map do |file|
      JSON.parse(File.read(file)).fetch("contracts").flat_map { _1.fetch("typed", []) }
    end
    direct = Hash.new { |h, k| h[k] = [] }
    inherited = Hash.new { |h, k| h[k] = [] }
    members.each do |m|
      name = m.fetch("name")
      direct["#{m.fetch('owner')}##{name}"] << m.fetch("type")
      if m["answered_by"]
        inherited["#{m['answered_by']}##{name}"] << m.slice("owner", "type", "expands").transform_keys(&:to_sym)
      end
    end
    [direct.transform_values(&:uniq), inherited.transform_values(&:uniq)]
  end
end

if $PROGRAM_NAME == __FILE__
  previous = nil
  local_calls = false
  local_constants = false
  arity = nil
  OptionParser.new do |options|
    options.on("--core-arity") do
      require_relative "rails_inline_arity"
      arity = RailsInline::CoreArity.new
    end
    options.on("--local-constants") { local_constants = true }
    options.on("--local-calls") { local_calls = true }
    options.on("--previous FILE") { |file| previous = JSON.parse(File.read(file), symbolize_names: true) }
  end.parse!
  repo, ref, *targets = ARGV
  abort "Usage: ruby rails_inline.rb RAILS_REPO REF [TARGET ...]" unless ref
  source = RailsInline::Snapshot.new(repo, ref, local_calls:, local_constants:)
  definitions = RailsInline::Snapshot.index(source.rows) if local_calls
  rows = source.inventory
  paths = rows.map { _1[:path] }.to_set
  contracts, inherited = RailsInline.contracts
  rows.each do |row|
    row[:core_arity] = arity.report(row.fetch(:types)) if arity
    row[:contracts] = contracts.fetch(row[:key], [])
    row[:receivers] = inherited.fetch(row[:key], [])
  end
  targets.each do |target|
    snapshot = RailsInline::Snapshot.new(repo, target, paths:, local_constants:)
    index = RailsInline::Snapshot.index(snapshot.rows)
    rows.each do |row|
      status = RailsInline::Snapshot.compare(row, index)
      (row[:comparisons] ||= {})[snapshot.sha] = status
      if local_constants && status == :same
        (row[:local_constants] ||= {})[snapshot.sha] = RailsInline.local_constants(row, source.constants, snapshot.constants)
      end
      if local_calls && status == :same
        (row[:local_calls] ||= {})[snapshot.sha] = RailsInline.local_calls(row, definitions, index)
      end
    end
  end
  rows.each { _1.delete(:sends); _1.delete(:uses_super) } if local_calls
  rows.each { _1.delete(:reads) } if local_constants
  report = {commit: source.sha, rows:}
  report[:rbs_version] = RBS::VERSION if arity
  if previous
    report[:previous] = previous.fetch(:commit)
    prior = previous.fetch(:rows).map { |r| r.merge(visibility: r[:visibility].to_sym, kind: r[:kind]&.to_sym) }
    report[:changes] = RailsInline.changes(prior, rows)
  end
  puts JSON.pretty_generate(report)
end
