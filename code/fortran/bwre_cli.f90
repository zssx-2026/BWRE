! BWRE/1 CLI -- thin wrapper around the bwre_engine library module.
program bwre_cli
  use bwre_engine, only: run_cli
  implicit none
  character(len=1024) :: scene_path, events_path, lang, arg
  integer :: nargs, i

  scene_path = ''
  events_path = ''
  lang = 'fortran'

  nargs = command_argument_count()
  i = 1
  do while (i <= nargs)
     call get_command_argument(i, arg)
     select case (trim(arg))
     case ('--scene')
        i = i + 1
        call get_command_argument(i, scene_path)
     case ('--events')
        i = i + 1
        call get_command_argument(i, events_path)
     case ('--lang')
        i = i + 1
        call get_command_argument(i, lang)
     case ('--svg')
        i = i + 1
     end select
     i = i + 1
  end do

  if (len_trim(scene_path) == 0) then
     write(0, '(A)') 'usage: bwre --scene <file.scene> [--events <file.events>] [--lang <id>]'
     stop 2
  end if

  call run_cli(scene_path, events_path, lang)
end program bwre_cli
