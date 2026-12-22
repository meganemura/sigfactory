# frozen_string_literal: true

# Where the type of a receiver is first lost, counted by the calls of the
# app that wait for it:
#
#   ruby receivers.rb <app> [<app> ...]
#
# <app> is the root of an app after a run, with the checker's document of
# the run beside it as <app>.json. A call `@story.user.name` with an unknown
# `@story` counts for `@story`, and one with a known `@story` counts for
# what `Story#user` returns. A local counts for the value of its first
# write in the same method, so the list names what a change could type.
# TOP sets how many places a kind lists (15 by default).
#
# Boundary: it reads the app's texts, the checker's document, and the kept
# decisions, and writes nothing. It follows no value from one method to
# another: the reason of the slot, which it prints, says what comes next.
require "json"
require "prism"

class OpportunityReceivers
  Root = Data.define(:kind, :name, :reason)

  def initialize(root)
    @root = root
    kept = JSON.parse(File.read(File.join(root, ".sigfactory/results.json"), encoding: "UTF-8"))
    @variables = kept["variables"].to_h { [[_1["owner"], _1["name"]], _1] }
    @parameters = kept["parameters"].to_h { [[_1["owner"], _1["method"], _1["parameter"]], _1] }
    @methods = kept["methods"].group_by { _1["name"] || _1["method"] }
  end

  def roots
    found = Hash.new(0)
    JSON.parse(File.read("#{@root}.json")).fetch("files").each do |file|
      next unless file["kind"] == "ruby" && file["path"].match?(%r{\A(app|lib)/})

      @calls = (file["calls"] || []).to_h { [[_1.dig("start", "line"), _1.dig("start", "column"), _1.dig("end", "line"), _1.dig("end", "column")], _1] }
      walk(Prism.parse(File.read(File.join(@root, file["path"]), encoding: "UTF-8")).value, [], nil, nil, {}) { found[_1] += 1 }
    end
    found
  end

  private

  def call_of(node)
    at = node.location
    @calls[[at.start_line, at.start_column, at.end_line, at.end_column]]
  end

  def walk(node, scope, method, body, locals, &)
    case node
    when Prism::ClassNode, Prism::ModuleNode
      scope += [node.constant_path.slice]
      method = body = nil
    when Prism::DefNode
      method = node
      body = node
      locals = named(node.parameters).to_h { [_1, :parameter] }
    when Prism::BlockNode, Prism::LambdaNode
      given = node.parameters
      locals = locals.merge(named(given.parameters).to_h { [_1, :block] }) if given.is_a?(Prism::BlockParametersNode)
    when Prism::CallNode
      kind = call_of(node)&.dig("receiver")
      yield root(node.receiver, scope, method, body, locals, 0) if node.receiver && kind && kind["type"] == "untyped" && !%w[const self].include?(kind["node"])
    end
    node.compact_child_nodes.each { walk(_1, scope, method, body, locals, &) }
  end

  def named(parameters) = parameters ? parameters.compact_child_nodes.filter_map { _1.name if _1.respond_to?(:name) } : []

  def root(node, scope, method, body, locals, depth)
    owner = "::#{scope.join("::")}"
    case node
    when Prism::ParenthesesNode
      inner = node.body
      return root(inner.body.last, scope, method, body, locals, depth) if inner.is_a?(Prism::StatementsNode)
    when Prism::InstanceVariableReadNode
      return Root.new("instance variable", "#{owner} #{node.name}", @variables.dig([owner, node.name.to_s], "reason"))
    when Prism::LocalVariableReadNode
      case locals[node.name]
      when :parameter
        said = method.receiver ? "self.#{method.name}" : method.name.to_s
        return Root.new("parameter", "#{owner}##{said} #{node.name}", @parameters.dig([owner, said, node.name.to_s], "reason"))
      when :block then return Root.new("block parameter", "#{owner} #{node.name}", nil)
      else
        write = body && depth < 8 && first_write(body, node.name)
        return root(write.value, scope, method, body, locals, depth + 1) if write
        return Root.new("local", "#{owner} #{node.name}", nil)
      end
    when Prism::CallNode
      call = call_of(node)
      return Root.new("app method", "#{owner}##{node.name}", reason_of(node.name, owner)) if node.receiver.nil?

      type = call&.dig("receiver", "type").to_s
      return root(node.receiver, scope, method, body, locals, depth) if type == "untyped" && !%w[const self].include?(call.dig("receiver", "node"))

      reached = (call && call["method_decls"] || []).first
      return Root.new("call result", reached || "#{type[0, 60]}##{node.name}", reason_of(node.name, reached.to_s.split(/[#.]/).first))
    end
    Root.new("other", node.class.name.split("::").last, nil)
  end

  def reason_of(name, owner)
    rows = @methods.fetch(name.to_s, [])
    (rows.find { _1["owner"] == owner } || (rows.first if rows.one?))&.dig("reason")
  end

  def first_write(node, name)
    pending = [node]
    until pending.empty?
      each = pending.shift
      return each if each.is_a?(Prism::LocalVariableWriteNode) && each.name == name

      pending = each.compact_child_nodes + pending
    end
  end
end

if $PROGRAM_NAME == __FILE__
  abort "ruby receivers.rb <app> [<app> ...]" if ARGV.empty?

  top = ENV.fetch("TOP", "15").to_i
  ARGV.each do |root|
    found = OpportunityReceivers.new(root).roots
    puts "#{File.basename(root)}: #{found.values.sum} calls on a receiver of unknown type, #{found.size} places"
    found.group_by { |each, _| each.kind }.sort_by { |_, rows| -rows.sum(&:last) }.each do |kind, rows|
      puts "  #{kind}: #{rows.sum(&:last)} calls, #{rows.size} places"
      rows.sort_by { |_, count| -count }.first(top).each { |each, count| puts "    #{count}\t#{each.name}\t#{each.reason.to_s[0, 170]}" }
    end
  end
end
