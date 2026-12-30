run "the_files_of_this_repository_have_no_mistake" {
  command = plan

  module {
    source = "./files"
  }

  variables {
    folder = ".."
  }

  assert {
    condition     = length(output.mistakes) == 0
    error_message = join("\n", output.mistakes)
  }
}
