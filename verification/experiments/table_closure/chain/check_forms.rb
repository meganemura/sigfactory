# frozen_string_literal: true

require "json"

if $PROGRAM_NAME==__FILE__
  require "sigfactory"
  abort "static checker only" unless ENV.fetch("SIGFACTORY_ALLOW_BOOT")=="0"
  paths = Dir.glob("{app,lib}/**/*.rb")
  variants = JSON.parse(File.read(ARGV.fetch(0)))
  ({"control"=>{}}.merge(variants)).each do |mode,overlay|
    project = Sigfactory::Project.open(Dir.pwd,refusals: Sigfactory::Workspace::REFUSALS)
    raise "Scarp required" unless Sigfactory::ScarpProject===project
    project.exact_joins(true)
    project.telling({},in_place:overlay) do
      rows = project.results(paths).map do |r|
        [r.path,r.line,r.owner,r.singleton,r.name,r.body,r.returns,r.built]
      end
      raise "missing results" if rows.empty?
      File.write("#{ARGV.fetch(1)}.#{mode}",JSON.generate(rows))
    end
  end
end
