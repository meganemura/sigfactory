# frozen_string_literal: true

require "json"
require "open3"
require "tmpdir"

module LeanToRuby
  class Unsupported < StandardError; end

  def self.run(*args)
    out, err, status = Open3.capture3(*args)
    raise Unsupported, err + out unless status.success?
    out
  end

  def self.extract(source, names, imports: [])
    mod = File.basename(source, ".lean")
    raise Unsupported, mod unless /\A[A-Z][a-zA-Z0-9_]*\z/.match?(mod)
    raise Unsupported, "invalid root" unless names.all? { /\A\w+(?:\.\w+)*\z/.match?(_1) }
    Dir.mktmpdir do |dir|
      env = { "LEAN_PATH" => ([dir] + imports).join(File::PATH_SEPARATOR) }
      run(env, "lean", "--root=#{File.dirname(source)}", "-o", "#{dir}/#{mod}.olean", source)
      driver = File.join(dir, "Driver.lean")
      File.write(driver, <<~LEAN)
        import #{mod}
        #{File.read(File.join(__dir__, "Export.lean"))}
        run_cmd Lean.Elab.Command.liftCoreM do
          for n in #{names.to_json} do
            IO.println ("LCNF " ++ (← ExportRuby.extract n.toName).compress)
      LEAN
      out = run(env, "lean", driver)
      decls = out.lines.grep(/^LCNF /) { JSON.parse(_1.delete_prefix("LCNF ")) }
      raise Unsupported, "missing declarations" unless decls.map(&:first) == names
      decls
    end
  end
end
