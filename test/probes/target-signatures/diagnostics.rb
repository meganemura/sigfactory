# frozen_string_literal: true

# The second target's signature can be regenerated while the first target
# loads its libraries. Schedule the edit within the cache lookup.
module TargetSignatures
  EXTRA = "target :tools do\n  signature \"types\"\n  check \"tools\"\nend\n"
  PATH = "types/more.rbs"
  TEXT = "class More\nend\n"

  def self.replace_folder(dir)
    path = File.join(dir, "types/tmp")
    File.rename(path, File.join(dir, "old"))
    File.write(path, "done")
  end

  def self.during_load(project, &edit)
    target = project.instance_variable_get(:@steep).targets.first
    active = false
    project.define_singleton_method(:around_the_texts) { active = true; super() }
    target.define_singleton_method(:new_env_loader) do
      if active
        active = false
        edit.call
      end
      super()
    end
  end
end
