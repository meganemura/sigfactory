# Is a template of a file the code finds at run time code from outside?

## What is unsure

```ruby
def settings(path) = YAML.safe_load(ERB.new(File.read(path)).result)
```

The file may be one the user of the project wrote, which is code from outside and changes no type.
It may as well be one the project wrote a moment before. Its tags can give a class of the project another method, and a text that writes tags is no Ruby as a whole, so the names in it are not read the way the code in a string is.
The text can also be put together so that the tags appear only when it runs (`format("<%% x %%>")`).

## What the code does now

Such a line leaves the types from the code of methods untyped, as a `def_method` of a template does.
Reading it as a `load` of the file was tried and left out: each way to tell a template the project writes from one it does not had a counterexample.

## Size

On a public gem of 119 places whose own signatures were taken away, one such line leaves 4 places typed. Without the line's effect, 31 are.

## What would settle it

A way to show that the path comes from outside the project, or a premise that a person accepts on code that writes template tags.
