# Devel::DumpTrace 使用手册

Perl 执行流程跟踪与变量值自动打印工具

## 1. 简介

`Devel::DumpTrace` 是 Perl
调试辅助模块，可在程序执行时自动输出源码行，并尝试显示该语句中变量的当前值。目标体验接近
Shell 的 `set -x`，并额外提供变量展开。

项目文档： - https://metacpan.org/pod/Devel::DumpTrace -
https://metacpan.org/dist/Devel-DumpTrace

> 注意：DumpTrace
> 依赖源码解析及运行时调试机制，不是解释器的万能变量快照。复杂语法或特殊变量可能无法准确展开。使用前建议在目标
> Perl 版本上验证。

## 2. 功能概览

  功能                    说明
----------------------- -----------------------------------
  执行行跟踪              输出执行到的源码语句及位置
  变量展开                尝试显示语句中的变量值
  Scalar / Array / Hash   支持显示常见数据结构
  TRACE 级别              控制输出详细程度
  PPI 解析器              安装 PPI 后可使用更强的源码解析
  输出重定向              Trace 通常写入 STDERR，可分离保存
  模块过滤                可控制深入跟踪哪些包/模块

## 3. 安装

### 3.1 使用 cpanm

``` bash
apt install cpanminus
cpanm Devel::DumpTrace
```

可选安装 PPI 解析器：

``` bash
cpanm PPI
```

### 3.2 使用 CPAN

``` bash
perl -MCPAN -e 'install Devel::DumpTrace'
```

### 3.3 检查安装

``` bash
perl -MDevel::DumpTrace -e 'print "Devel::DumpTrace OK\n"'
```

检查模块实际路径：

``` bash
perl -MDevel::DumpTrace -e 'print $INC{"Devel/DumpTrace.pm"}, "\n"'
```

检查 PPI：

``` bash
perl -MPPI -e 'print "PPI OK\n"'
```

若 PPI 未安装，命令会报模块缺失；这不必然意味着 DumpTrace 本身无法使用。

## 4. 基本使用

无需修改原始脚本，在启动 Perl 时增加调试参数。

原本：

``` bash
perl script.pl
```

Trace：

``` bash
perl -d:DumpTrace script.pl
```

指定级别：

``` bash
perl -d:DumpTrace=3 script.pl
```

原脚本带参数时，参数照常传递：

``` bash
perl -d:DumpTrace=3 build.pl target_a target_b
```

也可使用脚本的 Perl shebang
直接启动方式，但为避免环境和参数解析差异，调试时推荐显式调用 `perl`。

## 5. TRACE 详细等级

DumpTrace 支持 0--5 等级。使用前建议以实际安装版本的文档为准。

    TRACE 模式       大致行为
------- ---------- ----------------------------------
        0 Disable    关闭跟踪
        1 Quiet      每行输出，变量显示较简略
        2 Medium     每行输出，变量展开更充分
        3 Default    默认级别，变量较完整地展开
        4 Detailed   更详细的表达式求值前后信息
        5 Verbose    尽可能完整地展开变量，日志量最大

### 5.1 Level 1：Quiet

``` bash
perl -d:DumpTrace=1 script.pl
```

适合快速浏览执行路径，变量内容可能缩略。

### 5.2 Level 2：Medium

``` bash
perl -d:DumpTrace=2 script.pl
```

变量展示比 Level 1 更充分，适合一般排查。

### 5.3 Level 3：Default（建议入门）

``` bash
perl -d:DumpTrace=3 script.pl
```

默认级别，适合观察语句、变量和常见数据结构。

### 5.4 Level 4：Detailed

``` bash
perl -d:DumpTrace=4 script.pl
```

输出更详细的表达式与求值信息，适合分析赋值和复杂表达式。

### 5.5 Level 5：Verbose

``` bash
perl -d:DumpTrace=5 script.pl
```

尽可能完整展开变量，输出量及性能开销可能非常大。

也可尝试字符串级别：

``` bash
perl -d:DumpTrace=quiet script.pl
perl -d:DumpTrace=verbose script.pl
```

## 6. 输出示例

示例脚本 `demo.pl`：

``` perl
#!/usr/bin/perl

my $a = 1;
my $b = 3;

my $c = 2 * $a + 7 * $b;

my @d = ($a, $b, $c + $b);

print "c = $c\n";
print "d = @d\n";
```

运行：

``` bash
perl -d:DumpTrace demo.pl
```

输出形式可能类似：

``` text
>>>>> demo.pl:3: [__top__]: $a:1 = 1;
>>>>> demo.pl:4: [__top__]: $b:3 = 3;
>>>>> demo.pl:6: [__top__]: $c:23 = 2 * $a:1 + 7 * $b:3;
>>>>> demo.pl:8: [__top__]: @d:(1,3,26) = ($a:1, $b:3, $c:23 + $b:3);
```

输出格式可能因版本、解析器和实际语句而异；以上为示意。

Level 4
输出会更加详细，可能包括原始源码、变量展开后的表达式及结果，并带有分隔线。实际排版同样以运行结果为准。

## 7. 保存 Trace 日志

### 7.1 仅保存 Trace（正常输出保留在终端）

``` bash
perl -d:DumpTrace=3 script.pl 2>trace.log
```

### 7.2 分别保存 STDOUT 和 STDERR

``` bash
perl -d:DumpTrace=3 script.pl >stdout.log 2>trace.log
```

### 7.3 合并所有输出

``` bash
perl -d:DumpTrace=3 script.pl >all.log 2>&1
```

### 7.4 实时显示并保存

``` bash
perl -d:DumpTrace=4 script.pl 2>&1 | tee trace.log
```

注意：`tee` 命令会把合并后的标准输出和标准错误一起显示并保存。

## 8. PPI 解析器

DumpTrace 可使用 PPI（Perl Parsing Interface）进行源码解析。安装 PPI
后，DumpTrace 可自动使用它；PPI
解析通常比基础解析器更强，但仍不意味着所有 Perl 语法都能完美追踪。

安装：

``` bash
cpanm PPI
```

检查：

``` bash
perl -MPPI -e 'print "PPI installed\n"'
```

使用默认自动选择：

``` bash
perl -d:DumpTrace=4 script.pl
```

强制使用 PPI：

``` bash
perl -d:DumpTrace::PPI script.pl
```

强制使用基础解析器：

``` bash
perl -d:DumpTrace::noPPI script.pl
```

或：

``` bash
DUMPTRACE_NOPPI=1 perl -d:DumpTrace script.pl
```

## 9. 环境变量

以下配置项请以所安装版本的 POD 文档为准：

  环境变量            用途
------------------- -----------------------
  `DUMPTRACE_FH`      指定 Trace 输出文件
  `DUMPTRACE_LEVEL`   设置 Trace 级别
  `DUMPTRACE_NOPPI`   禁用 PPI
  `DUMPTRACE_PID`     输出进程 ID
  `DUMPTRACE_TIME`    输出时间信息
  `DUMPTRACE_COLOR`   设置输出颜色
  `DUMPTRACE_EXCL`    配置排除跟踪的包/模块

### 9.1 指定级别

``` bash
DUMPTRACE_LEVEL=4 perl -d:DumpTrace script.pl
```

### 9.2 输出 PID

``` bash
DUMPTRACE_PID=1 perl -d:DumpTrace=3 script.pl
```

适合排查多进程脚本。

### 9.3 时间信息

``` bash
DUMPTRACE_TIME=1 perl -d:DumpTrace=3 script.pl
```

### 9.4 彩色输出

``` bash
DUMPTRACE_COLOR="bold yellow on_black" perl -d:DumpTrace script.pl
```

彩色输出需要相应 ANSI 颜色模块支持，具体依赖以安装版本为准。

### 9.5 指定日志文件

``` bash
DUMPTRACE_FH=trace.log perl -d:DumpTrace script.pl
```

### 9.6 组合配置

``` bash
DUMPTRACE_PID=1 \
DUMPTRACE_TIME=1 \
DUMPTRACE_FH=trace.log \
perl -d:DumpTrace=4 script.pl
```

## 10. Include / Exclude：控制模块跟踪范围

大型 Perl
程序可能加载大量模块，跟踪范围过大将导致日志非常多。可通过包过滤模式控制要深入跟踪的模块。

### 10.1 Include 示例

仅深入跟踪 `Foo::Bar`：

``` bash
perl -d:DumpTrace=+Foo::Bar script.pl
```

跟踪 Foo 下的子包（模式示例）：

``` bash
perl -d:DumpTrace=+Foo::.* script.pl
```

### 10.2 Exclude 示例

排除 `Foo::Bar`：

``` bash
perl -d:DumpTrace=-Foo::Bar script.pl
```

排除 Bar 下子包：

``` bash
perl -d:DumpTrace=-Bar::.* script.pl
```

过滤表达式的匹配规则、优先级及与 TRACE
数字等级的组合方式，建议先对小脚本验证，避免参数被解释成不同的 TRACE
等级或模式。

## 11. 构建脚本调试示例

示例 `build.pl`：

``` perl
#!/usr/bin/perl

my $target = "gd32";

sub get_files {
    my @files = ("main.c", "driver.c", "utils.c");
    return @files;
}

sub build {
    my (@files) = @_;

    foreach my $file (@files) {
        my $cmd = "gcc -c $file";
        system($cmd);
    }
}

my @files = get_files();
build(@files);
```

使用 Level 3：

``` bash
perl -d:DumpTrace=3 build.pl 2>trace.log
```

可重点检查： - `$target` 的赋值时机和值； - `get_files()`
的调用和返回值； - `@files` 的内容； - `build()` 的实参； -
循环迭代情况； - `$cmd` 的拼接结果。

深入模式：

``` bash
perl -d:DumpTrace=4 build.pl 2>trace.log
```

快速搜索日志：

``` bash
grep -nE 'cmd|gcc|driver.c' trace.log
```

## 12. 性能与兼容性限制

-   **性能开销：**
    开启跟踪可能显著拖慢程序，复杂项目中可能达到数十倍；避免对完整生产构建长时间使用高等级
    Trace。
-   **变量准确性：**
    变量展开是调试辅助信息，不应当作为程序逻辑或数据正确性的权威依据。
-   **复杂语法：** 多行表达式、`map` /
    `grep`、特殊变量、隐式变量等可能无法完美展示。
-   **函数参数：** `@_` 等调试器相关变量的显示可能受到限制。
-   **版本兼容：** 老版本
    Perl、模块依赖及系统编译环境可能影响安装和运行。
-   **日志规模：** Level 4、5
    可能产生大量输出；优先在小脚本或目标模块范围内测试。

## 13. 命令速查表

---------------------------------------------------------------------------------------------
  目的                                命令
----------------------------------- ---------------------------------------------------------
  默认跟踪                            `perl -d:DumpTrace script.pl`

  Level 1                             `perl -d:DumpTrace=1 script.pl`

  Level 2                             `perl -d:DumpTrace=2 script.pl`

  Level 3                             `perl -d:DumpTrace=3 script.pl`

  Level 4                             `perl -d:DumpTrace=4 script.pl`

  Level 5                             `perl -d:DumpTrace=5 script.pl`

  Quiet                               `perl -d:DumpTrace=quiet script.pl`

  Verbose                             `perl -d:DumpTrace=verbose script.pl`

  保存 Trace                          `perl -d:DumpTrace=3 script.pl 2>trace.log`

  分离 stdout / trace                 `perl -d:DumpTrace=3 script.pl >stdout.log 2>trace.log`

  合并日志                            `perl -d:DumpTrace=3 script.pl >all.log 2>&1`

  PID                                 `DUMPTRACE_PID=1 perl -d:DumpTrace=3 script.pl`

  时间信息                            `DUMPTRACE_TIME=1 perl -d:DumpTrace=3 script.pl`

  安装 PPI                            `cpanm PPI`

  强制 PPI                            `perl -d:DumpTrace::PPI script.pl`

  禁用 PPI                            `perl -d:DumpTrace::noPPI script.pl`
  ---------------------------------------------------------------------------------------------

## 14. 官方资源

-   Devel::DumpTrace 手册：https://metacpan.org/pod/Devel::DumpTrace
-   CPAN 发行包：https://metacpan.org/dist/Devel-DumpTrace
-   模块源码：https://metacpan.org/dist/Devel-DumpTrace/source/lib/Devel/DumpTrace.pm
-   PPI
    解析器源码：https://metacpan.org/dist/Devel-DumpTrace/source/lib/Devel/DumpTrace/PPI.pm

## 15. 推荐的实际使用方式

对于 Linux 构建系统、Makefile 生成流程或 Perl 配置处理脚本，建议先使用
Level 3：

``` bash
perl -d:DumpTrace=3 your_script.pl 2>trace.log
```

当变量或表达式不够清晰时，切换 Level 4：

``` bash
perl -d:DumpTrace=4 your_script.pl 2>trace.log
```

Level 3 用于观察整体执行流程，Level 4 用于深入分析表达式，Level 5
用于特定疑难变量的细致排查。

**建议先在目标 Perl
环境上用小脚本验证参数与输出格式，再应用到完整构建脚本。**
