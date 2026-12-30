# frozen_string_literal: true

# Use the installed product and frozen signatures. This never invokes
# the signature writer and does not change the original slot ledger.
require "json"

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  project = Sigfactory::Project.open(Dir.pwd,refusals: File.join(Dir.pwd,Sigfactory::Workspace::REFUSALS))
  raise "wrong backend" unless project.instance_of?(Sigfactory::Project)
  paths = Dir.glob("{app,lib}/**/*.rb")
  [true,false].each do |exact|
    project.exact_joins(exact)
    results = project.results(paths).map do |r|
      [r.path,r.line,r.owner,r.singleton,r.name,r.body,r.returns,r.built]
    end
    nodes = {}
    project.send(:checked_sources,paths).each do |path|
      file = project.send(:checked_file,path)
      typing = file.typing
      next unless typing && file.node
      nodes[path.to_s] = [file.node,*project.send(:parents_of,file.node).keys].filter_map do |node|
        loc = node.location.expression
        next unless loc
        decl = project.send(:called_method,node,typing) if %i[send csend].include?(node.type)
        [loc.line,loc.column,loc.last_line,loc.last_column,node.type,project.send(:type_of,node,typing),decl]
      end
    end
    File.write("#{ARGV.fetch(0)}.#{exact}",JSON.generate([results,nodes]))
  end
end
