# frozen_string_literal: true

# Static projection using the host Action View, without booting any target.
require "action_controller"
require "action_view"
require_relative "../../lib/sigfactory/reflect"

def named_token?(tree, names)
  return false unless tree.is_a?(Array)
  return names.include?(tree[1]) if %i[@ident @ivar @tstring_content].include?(tree.first)

  tree.any? { |child| named_token?(child, names) }
end

gate = Sigfactory::Reflect::PlainTemplates
parser = ActionView::Resolver::PathParser.new
abort "pass target roots" if ARGV.empty?
names = gate.lookup_names
pattern = Regexp.union(names + gate::SENDS)
ARGV.each do |root|
  views = File.join(root, "app/views")
  abort "missing views" unless File.directory?(views)
  rows = Dir.glob("**/*", base: views).filter_map do |inside|
    file = File.join(views, inside)
    next unless File.file?(file)
    parsed = parser.parse(inside)
    handler = parsed.details.handler
    next :unregistered unless handler
    gate.plain?(file, parsed, handler) ? :accepted : :refused
  rescue StandardError, SyntaxError
    :error
  end
  vetoes = Dir.glob("**/*.{rb,rake}", base: root).filter_map do |inside|
    next if gate::UNREAD.include?(inside.split("/").first)
    text = File.read(File.join(root, inside), encoding: "UTF-8")
    next unless text.valid_encoding? && text.match?(pattern)
    tree = Ripper.sexp(text)
    next :parse unless tree
    next unless gate.lookup_moved?(tree, names)
    computed = gate.lookup_moved?(tree, [])
    named = named_token?(tree, names)
    raise "unknown veto" unless computed || named
    next :both if computed && named
    computed ? :computed : :named
  end
  raise "veto mismatch" unless gate.moved?(root) == vetoes.any?
  p [ActionPack.version.to_s, File.basename(root), vetoes.tally, rows.size, rows.tally]
end
