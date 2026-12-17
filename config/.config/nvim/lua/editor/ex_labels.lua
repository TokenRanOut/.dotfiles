local M = {}
local english
local chinese = {}

-- The command list comes from the running Neovim. Share translations only for aliases with the same meaning.
local function labels(rows)
  for commands, summary in rows:gmatch("([^%s]+) +([^\n]+)") do
    for command in commands:gmatch("[^,]+") do chinese[command] = summary end
  end
end

labels([[
! 执行外部命令或过滤指定行
!! 重复上次的外部命令
#,number 显示行号和内容
&,~ 重复上次替换
< 减小缩进
> 增加缩进
= 显示行号
@ 执行寄存器里的命令
@@ 再次执行上次的寄存器
2match,3match 添加一组匹配高亮
append 在指定行之后插入文本
aboveleft,leftabove 在左侧或上方打开新窗口
all 为参数列表中的每个文件开窗
args 查看或设置文件参数列表
argadd 添加文件到参数列表
argdedupe 去除参数列表中的重复文件
argdelete 从参数列表移除文件
argedit 加入参数列表并编辑文件
argdo 对参数列表中的每个文件执行命令
argglobal 使用全局参数列表
arglocal 使用窗口独立的参数列表
argument 编辑参数列表中的指定文件
ascii 显示光标处字符的编码
autocmd 查看或定义自动命令
augroup 选择自动命令组
buffer 切换到指定缓冲区
ball,sball 为所有缓冲区开窗
badd 添加文件到缓冲区列表
balt 添加缓冲区并设为备用文件
bdelete 从列表中移除缓冲区
belowright,rightbelow 在右侧或下方打开新窗口
bfirst,brewind 切换到第一个缓冲区
blast 切换到最后一个缓冲区
bmodified 切换到下一个有修改的缓冲区
bnext 下一个缓冲区
bprevious,bNext 上一个缓冲区
botright 在底部或最右侧打开窗口
break 退出当前循环
breakadd 添加脚本调试断点
breakdel 删除脚本调试断点
breaklist 列出脚本调试断点
browse 使用文件选择对话框
bufdo 对每个缓冲区执行命令
buffers,ls,files 列出缓冲区
bunload 卸载缓冲区
bwipeout 完全移除缓冲区
change 替换指定行的内容
call 调用函数
catch 捕获异常
cd,chdir 切换工作目录
center 居中对齐文本
changes 查看修改位置历史
checkhealth 检查编辑器和插件的运行环境
checkpath 列出引用的文件
checktime 检查磁盘上的文件是否已更改
clearjumps 清空跳转历史
close 关闭当前窗口
copy,t 复制行到指定位置
colorscheme 设置或查看配色方案
command 查看或定义用户命令
comclear 清空用户命令
compiler 选择编译器设置
continue 进入循环的下一轮
confirm 执行需要确认的命令
const 定义常量
cquit 以错误状态退出编辑器
delete 删除行
debug 以调试模式执行命令
debuggreedy 从常规输入读取调试命令
defer 在当前函数返回时执行
delcommand 删除用户命令
delfunction 删除函数
delmarks 删除位置标记
detach 断开当前界面
diffupdate 刷新差异
diffget 从另一侧取回差异
diffoff 关闭差异模式
diffpatch 应用补丁并显示差异
diffput 将差异应用到另一侧
diffsplit 在分屏中比较文件
diffthis 将当前窗口加入差异比较
digraphs 查看或定义双字符输入
display,registers 查看寄存器内容
djump 跳到宏定义
dlist 列出匹配的宏定义
doautocmd 在当前缓冲区触发自动命令
doautoall 在所有缓冲区触发自动命令
drop 在已有窗口打开指定文件
dsearch 查找宏定义
dsplit 分屏并跳到宏定义
edit,ex 编辑文件
earlier 撤销到较早的修改
echo 显示表达式的值
echoerr 显示错误消息
echohl 设置消息的高亮
echomsg 显示消息并记入消息历史
echon 显示值且不换行
else 条件不满足时执行
elseif 检查另一项条件
emenu 执行菜单项
endif 结束条件分支
endfor 结束遍历循环
endfunction 结束函数定义
endtry 结束异常处理
endwhile 结束条件循环
enew 新建空白缓冲区
eval 计算表达式
execute 将表达式的值作为命令执行
exit,xit 保存修改并退出窗口
exusage 查看 Ex 命令索引
fclose 关闭浮动窗口
file 查看文件信息或更改缓冲区文件名
filetype 查看或配置文件类型检测
filter 筛选后续命令的输出
find 在搜索路径中查找并编辑文件
finally 异常处理结束前始终执行
finish 结束当前脚本
first,rewind 编辑参数列表中的第一个文件
fold 创建折叠
foldclose 收起折叠
folddoopen 对展开的行执行命令
folddoclosed 对折叠的行执行命令
foldopen 展开折叠
for 遍历列表
function 查看或定义函数
global 对匹配的行执行命令
goto 跳到指定字节位置
grep 使用外部搜索程序并生成结果列表
grepadd 将外部搜索结果追加到结果列表
gui,gvim 启动图形界面
help 打开帮助
helpclose 关闭帮助窗口
helpgrep 搜索帮助文档
helptags 为帮助文档生成标签索引
highlight 查看或设置高亮组
hide 隐藏当前缓冲区
history 查看命令或搜索历史
horizontal 水平执行后续开窗命令
insert 在指定行之前插入文本
if 按条件执行命令
ijump 跳到包含文件中的标识符
ilist 列出标识符的匹配位置
intro 显示编辑器欢迎信息
iput 粘贴寄存器内容并调整缩进
isearch 显示首个标识符匹配
isplit 分屏并跳到标识符
join 合并行
jumps 查看跳转历史
k,mark 设置位置标记
keepalt 保留备用文件
keepmarks 尽量保留标记的位置
keepjumps 保留跳转历史
keeppatterns 保留上次的搜索表达式
list 显示行内不可见字符
last 编辑参数列表中的最后一个文件
language 设置或查看界面语言
later 恢复到较晚的修改
lcd,lchdir 切换当前窗口的工作目录
left 左对齐文本
let 查看变量或赋值
lgrep 搜索文件并生成当前窗口的位置列表
lgrepadd 追加搜索结果到当前窗口的位置列表
lhelpgrep 搜索帮助并生成位置列表
lmake 执行构建并将结果放入位置列表
loadkeymap 加载字符输入映射
loadview 恢复窗口视图
lockmarks 执行命令时固定标记位置
lockvar 锁定变量
lsp 管理语言服务器
ltag 跳到标签并在位置列表中列出匹配
lua 执行 Lua 代码
luado 对指定行执行 Lua 代码
luafile 执行 Lua 文件
lvimgrep 在文件中搜索并生成位置列表
lvimgrepadd 将文件匹配追加到位置列表
move 移动行
make 执行构建命令
marks 查看位置标记
match 设置匹配文本的高亮
menutranslate 翻译菜单文字
messages 查看消息记录
mkexrc,mkvimrc 将当前键位和选项写入配置文件
mksession 保存编辑会话
mkspell 生成拼写词典
mkview 保存窗口视图
mode 查看或更改显示模式
next 编辑参数列表中的下一个文件
new 新建水平分屏
noautocmd 执行命令时跳过自动命令
nohlsearch 清除当前搜索高亮
normal 执行普通模式按键
noswapfile 执行命令时不创建交换文件
oldfiles 列出最近编辑的文件
only 只保留当前窗口
options 浏览编辑器选项
packadd 加载指定扩展包
packloadall 加载启动扩展包
pbuffer 在预览窗口显示缓冲区
pclose 关闭预览窗口
pedit 在预览窗口打开文件
print 显示指定行
profdel 移除性能分析目标
profile 配置性能分析
pop 沿标签栈返回
popup 显示指定的弹出菜单
ppop 在预览窗口沿标签栈返回
preserve 将修改保存到交换文件
previous,Next 编辑参数列表中的上一个文件
psearch 在预览窗口显示标识符匹配
ptag 在预览窗口跳到标签
ptjump 在预览窗口跳到匹配的标签
ptselect 在预览窗口选择标签匹配
put 粘贴寄存器内容
pwd 显示当前工作目录
quit 退出当前窗口
quitall,qall 退出所有窗口
read 将文件或命令输出读入当前缓冲区
recover 从交换文件恢复修改
redo 重做修改
redir 重定向消息输出
redraw 重绘屏幕
redrawstatus 重绘状态栏
redrawtabline 重绘标签栏
resize 调整当前窗口大小
restart 重新启动 Neovim
retab 重新计算制表符与空格
return 从函数返回
right 右对齐文本
rshada,rviminfo 读取编辑历史与标记
rundo 读取撤销历史
runtime 在运行时目录中查找并执行脚本
substitute 查找并替换文本
sNext,sprevious 分屏编辑参数列表中的上一个文件
sandbox 在沙箱中执行命令
sargument 分屏编辑参数列表中的指定文件
sall 为参数列表中的所有文件创建分屏
saveas 文件另存为
sbuffer 在分屏中打开缓冲区
sbNext,sbprevious 分屏打开上一个缓冲区
sbfirst,sbrewind 分屏打开第一个缓冲区
sblast 分屏打开最后一个缓冲区
sbmodified 分屏打开下一个有修改的缓冲区
sbnext 分屏打开下一个缓冲区
scriptnames 列出已加载的脚本
scriptencoding 设置脚本编码
set 查看或设置选项
setfiletype 指定文件类型
setglobal 查看或设置全局选项
setlocal 查看或设置局部选项
sfind 在搜索路径中查找文件并分屏编辑
sfirst,srewind 分屏打开参数列表中的第一个文件
sign 管理行旁标记
silent 静默执行命令
sleep 暂停指定时间
slast 分屏打开参数列表中的最后一个文件
smagic 使用 magic 正则语法替换
snext 分屏打开参数列表中的下一个文件
snomagic 使用 nomagic 正则语法替换
sort 排序指定行
source 执行脚本文件
spelldump 查看拼写词典中的单词
spellgood 将单词标记为拼写正确
spellinfo 查看拼写词典信息
spellrare 将单词标记为罕见词
spellrepall 在文件中重复上次拼写更正
spellundo 撤销对拼写词典的标记
spellwrong 将单词标记为拼写错误
split 创建水平分屏
stop,suspend 挂起编辑器
stag 分屏并跳到标签
startinsert 进入插入模式
startgreplace 进入虚拟替换模式
startreplace 进入替换模式
stopinsert 离开插入或替换模式
stjump 分屏并跳到匹配的标签
stselect 分屏并选择标签匹配
sunhide,unhide 为已加载的缓冲区开窗
sview 在分屏中只读打开文件
swapname 查看交换文件名
syntax 查看或设置语法高亮
syntime 分析语法高亮耗时
syncbind 对齐绑定滚动的窗口
tabNext,tabprevious 上一个标签页
tabclose 关闭当前标签页
tabdo 在每个标签页执行命令
tabedit 在新标签页编辑文件
tabfind 在搜索路径中查找文件并在新标签页编辑
tabfirst,tabrewind 第一个标签页
tablast 最后一个标签页
tabmove 移动标签页
tabnew 新建标签页
tabnext 下一个标签页
tabonly 只保留当前标签页
tabs 列出标签页
tab 让后续开窗命令使用新标签页
tag 跳到标签定义
tags 查看标签跳转栈
tcd,tchdir 切换当前标签页的工作目录
terminal 打开终端
throw 抛出异常
tjump 跳到标签，有多个匹配时选择
tmenu 设置菜单提示
topleft 在顶部或最左侧打开窗口
trust 管理受信任的文件
try 开始异常处理
tselect 选择标签匹配
tunmenu 删除菜单提示
undo 撤销修改
undojoin 与上一次修改一起撤销
undolist 显示撤销历史分支
uniq 去除相邻重复行
unlet 删除变量
unlockvar 解锁变量
unsilent 显示后续命令的消息
update 仅在有修改时保存文件
vglobal 对不匹配的行执行命令
version 查看编辑器版本
verbose 显示命令的详细执行信息
vertical 垂直执行后续开窗命令
vimgrep 在文件中查找匹配并生成结果列表
vimgrepadd 在结果列表中追加文件匹配
visual 从 Ex 模式进入普通编辑
viusage 查看普通模式命令索引
view 以只读方式打开文件
vnew 新建垂直分屏
vsplit 创建垂直分屏
windo 在每个窗口执行命令
write 保存文件或写出指定行
wNext,wprevious 保存并编辑上一个文件
wall 保存所有修改过的文件
while 按条件循环
winsize 查看或设置窗口大小
wincmd 执行窗口操作
winpos 查看或设置窗口位置
wnext 保存并编辑下一个文件
wq 保存文件并退出当前窗口
wqall,xall 保存修改并退出所有窗口
wshada,wviminfo 写出编辑历史与标记
wundo 将撤销历史写入文件
yank 复制指定行到寄存器
z 显示当前位置附近的行
connect 连接到 Neovim 服务
ownsyntax 为窗口单独设置语法高亮
simalt 模拟菜单快捷键
Inspect 查看光标处的高亮和语法信息
InspectTree 查看当前文件的语法树
EditQuery 编辑语法树查询
Man 查看系统手册
Open 使用系统应用打开文件或网址
Tutor 打开交互式教程
UpdateRemotePlugins 更新远程插件清单
DoMatchParen 启用配对括号高亮
NoMatchParen 禁用配对括号高亮
MatchDebug 显示配对跳转调试信息
MatchEnable 启用配对跳转
MatchDisable 禁用配对跳转
Explore 打开目录浏览器
Hexplore,Sexplore 在水平分屏浏览目录
Vexplore 在垂直分屏浏览目录
Texplore 在新标签页浏览目录
Lexplore 在侧栏浏览目录
Nexplore 浏览下一个匹配的文件
Pexplore 浏览上一个匹配的文件
Nread 读取远程文件
Nwrite 写入远程文件
Nsource 执行远程脚本
Ntree 以树形浏览远程目录
NetUserPass 设置远程文件访问用户
]])

local modes = {
  [""] = "", a = "所有模式：", c = "命令行模式：", i = "插入模式：", l = "语言映射：",
  v = "可视与选择模式：", x = "可视模式：", s = "选择模式：", n = "普通模式：",
  o = "操作符等待模式：", t = "终端模式：", tl = "终端模式：",
}
local mappings = {
  map = "查看或设置按键映射", mapclear = "清除按键映射", noremap = "设置非递归按键映射", unmap = "移除按键映射",
  menu = "查看或设置菜单项", noremenu = "设置非递归菜单项", unmenu = "移除菜单项",
  abbrev = "查看或设置缩写", abbreviate = "查看或设置缩写", abclear = "清空缩写",
  noreabbrev = "设置非递归缩写", unabbrev = "移除缩写", unabbreviate = "移除缩写",
}
for prefix, mode in pairs(modes) do
  for suffix, action in pairs(mappings) do
    local name = prefix .. suffix
    if not chinese[name] then chinese[name] = mode .. action end
  end
end

local locations = {
  Next = "上一个位置", previous = "上一个位置", next = "下一个位置", Nfile = "上一个文件的位置",
  pfile = "上一个文件的位置", nfile = "下一个文件的位置", above = "当前行上方的位置", below = "当前行下方的位置",
  after = "光标之后的位置", before = "光标之前的位置", bottom = "滚动到底部", close = "关闭列表",
  open = "打开列表", window = "有条目时打开列表", do_ = "对每个条目执行命令", fdo = "对每个文件执行命令",
  first = "跳到第一项", rewind = "跳到第一项", last = "跳到最后一项", list = "列出条目",
  newer = "切换到较新的列表", older = "切换到较早的列表", history = "查看列表历史",
}
for prefix, list in pairs({ c = "Quickfix 结果列表", l = "窗口位置列表" }) do
  for suffix, action in pairs(locations) do chinese[prefix .. suffix:gsub("_$", "")] = list .. "：" .. action end
  chinese[prefix .. prefix] = list .. "：跳到指定条目"
  for input, label in pairs({ buffer = "缓冲区", expr = "表达式", file = "文件" }) do
    chinese[prefix .. input] = list .. "：从" .. label .. "读取结果并跳到第一项"
    chinese[prefix .. "add" .. input] = list .. "：从" .. label .. "追加结果"
    chinese[prefix .. "get" .. input] = list .. "：从" .. label .. "读取结果"
  end
end
for suffix, label in pairs({ Next = "上一个", previous = "上一个", next = "下一个",
  first = "第一个", rewind = "第一个", last = "最后一个" }) do
  chinese["t" .. suffix] = "跳到" .. label .. "标签匹配"
  chinese["pt" .. suffix] = "在预览窗口跳到" .. label .. "标签匹配"
end
for prefix, language in pairs({ py3 = "Python 3", python3 = "Python 3", py = "Python",
  python = "Python", pyx = "Python", pythonx = "Python", perl = "Perl", ruby = "Ruby",
  tcl = "Tcl", mz = "MzScheme", mzscheme = "MzScheme" }) do
  chinese[prefix], chinese[prefix .. "file"] = "执行 " .. language .. " 代码", "执行 " .. language .. " 文件"
  chinese[prefix .. "do"] = "对指定行执行 " .. language .. " 代码"
end

local function read_index()
  local path = vim.fs.joinpath(vim.env.VIMRUNTIME, "doc", "index.txt")
  local summaries, section, previous = {}, false, nil
  if vim.fn.filereadable(path) == 0 then return summaries end
  for _, line in ipairs(vim.fn.readfile(path)) do
    if not section then
      section = line:find("*ex-cmd-index*", 1, true) ~= nil
    else
      local name, summary = line:match("^|:[^|]*|%s+:([^%s]+)%s+(.+)")
      if name then
        previous = name:gsub("[%[%]]", "")
        summaries[previous] = summary
      elseif previous and line:match("^\t+%S") then
        summaries[previous] = summaries[previous] .. " " .. vim.trim(line)
      else
        previous = nil
      end
    end
  end
  return summaries
end

function M.get(name)
  english = english or read_index()
  return english[name] or (chinese[name] and name), chinese[name]
end

return M
