" ============================================================================
" 1. Core Initialization
" ============================================================================
unlet! skip_defaults_vim                         " Allow defaults even if the system vimrc disabled them.
source $VIMRUNTIME/defaults.vim                  " Load defaults for cursor restoration and terminal key timing.

let mapleader = " " |                            " Use Space as the prefix for custom shortcuts.

syntax enable |                                  " Highlight syntax based on the file type.
filetype plugin indent on                        " Load editing and indentation rules for each file type.

set encoding=utf-8                               " Use UTF-8 to represent text inside Vim.
set backspace=indent,eol,start                   " Backspace over auto-indent, line breaks, and where typing began.

" ============================================================================
" 2. Display & Navigation
" ============================================================================
set number                                       " Show the line number beside each line.
set scrolloff=5                                  " Keep up to five lines of context above and below the cursor.
set sidescrolloff=5                              " Keep horizontal context when long lines scroll instead of wrap.
set signcolumn=yes                               " Reserve a column for markers so text stays put when they appear.

set wildmenu                                     " Show command-line completions when you press Tab.
set wildmode=longest:full,full                   " Try the common prefix first, then cycle through full matches.
set laststatus=2                                 " Always show the status line, even with one window.
set showcmd                                      " Display unfinished commands as you type them.

set splitbelow                                   " Open new horizontal splits below the current window.
set splitright                                   " Open new vertical splits to the right.

" set termguicolors                              " Uncomment for 24-bit color if your terminal supports it.

" ============================================================================
" 3. Tabs & Indentation
" ============================================================================
set shiftwidth=4                                 " Indent four columns. Literal tabs still default to eight.
set softtabstop=-1                               " In Insert mode, Tab and Backspace use shiftwidth.
set expandtab                                    " Insert spaces when pressing Tab. Filetypes can override this.
set autoindent                                   " Start new lines at the previous line's indentation.

" ============================================================================
" 4. Search Behavior
" ============================================================================
set incsearch                                    " Show matches while you type a search.
set hlsearch                                     " Keep search matches highlighted afterward.
set ignorecase                                   " Search without matching letter case by default.
set smartcase                                    " Match letter case if the search contains an uppercase letter.

" ============================================================================
" 5. Files, History & Clipboard
" ============================================================================
set hidden                                       " Keep unsaved edits in memory when switching buffers.
set autoread                                     " Reload files changed on disk if there are no unsaved edits.
set confirm                                      " Ask before abandoning unsaved edits.

set mouse=a                                      " Let Vim handle mouse clicks, selection, and scrolling.
set history=1000                                 " Remember up to 1000 commands and 1000 searches.

" Regular yanks and puts use Vim's own registers. The "+y and "+p commands
" need a clipboard-enabled Vim and access to the system clipboard. If
" vim --version reports -clipboard, use your terminal or tmux clipboard.

" ============================================================================
" 6. Swap, Backup & Persistent Undo
" ============================================================================
if !isdirectory($HOME . "/.vim/swap")
  call mkdir($HOME . "/.vim/swap", "p", 0700)    " The 0700 mode limits access to your account.
endif

if !isdirectory($HOME . "/.vim/backup")
  call mkdir($HOME . "/.vim/backup", "p", 0700)
endif

if !isdirectory($HOME . "/.vim/undo")
  call mkdir($HOME . "/.vim/undo", "p", 0700)
endif

set directory=$HOME/.vim/swap//                  " Store crash recovery files. The // uses full paths in swap names.

set nobackup                                     " Remove the temporary backup after a successful write.
set writebackup                                  " Keep a temporary backup while overwriting a file.
set backupdir=$HOME/.vim/backup//                " Store write backups outside the files' directories.

set undofile                                     " Save undo history across sessions, including deleted text.
set undodir=$HOME/.vim/undo//                    " Store undo history files under ~/.vim.

" ============================================================================
" 7. Key Mappings
" ============================================================================

nnoremap <silent> <leader>h :nohlsearch<CR>|     " Press Space then h in Normal mode to clear search highlights.
