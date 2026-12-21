# frozen_string_literal: true

require "action_view"
require "action_controller"
require "ripper"

abort "pass target roots" if ARGV.empty?
ARGV.each do |root|
  files = Dir.glob(File.join(root, "app/views/**/*.erb"))
  abort "missing ERB files" if files.empty?
  handler = ActionView::Template.handler_for_extension(:erb)
  parser = ActionView::Resolver::PathParser.new
  counts = files.map do |path|
    name = path.delete_prefix(File.join(root, "app/views/"))
    parsed = parser.parse(name)
    source = File.read(path)
    template = ActionView::Template.new(source.dup, path, handler, locals: [], format: parsed.details.format,
                                        variant: parsed.details.variant, virtual_path: parsed.path.virtual)
    body = "def __view\n#{handler.call(template, source)}\nend"
    next :unparsed unless Ripper.sexp(body)
    Ripper.lex(body).any? { |_, type, token, _| type == :on_kw && token == "rescue" } ? :rescue : :other
  rescue StandardError, SyntaxError
    :error
  end
  p [File.basename(root), files.size, counts.tally]
end
