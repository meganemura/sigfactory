module WorkDir
  def dup
    copy = super
    copy[:chdir] = "." if copy[:chdir] == :work
    copy
  end
end
Hash.prepend(WorkDir)
