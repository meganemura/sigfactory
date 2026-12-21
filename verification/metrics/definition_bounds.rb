# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require "open3"
require "json"

ARGV.each do |root|
  git = lambda do |*args|
    out, status = Open3.capture2("git", "-C", root, *args)
    raise unless status.success?
    out
  end
  revision = git.call("rev-parse", "HEAD").strip
  paths = git.call("ls-files", "-z", "--", "app", "lib").split("\0").grep(/\.rb\z/)
  raise "missing sources" if paths.empty?
  git.call("diff", "--quiet", "HEAD", "--", "app", "lib")
  texts = paths.to_h { |p| [p, File.read(File.join(root, p))] }
  raise "parse failed" unless texts.values.all? { Prism.parse(_1).success? }
  defs = Sigfactory::Redefined.definitions(texts)
  counts = defs.map do |d|
    next d.names ? :bounded : :unknown_name if d.owners
    next :unknown_owner if d.names
    node = Prism.parse(texts.fetch(d.path)).value.breadth_first_search do |n|
      n.is_a?(Prism::CallNode) && n.location.start_offset == d.offset
    end
    case node&.name
    when :public_send then :both_public_send
    when :prepend then :both_prepend
    else :both_other
    end
  end.tally
  puts JSON.generate(revision:, files: paths.size, definitions: defs.size, counts:)
end
