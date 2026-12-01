#!/usr/bin/expect
# ============================================================
# device_loop.exp
#
# 功能:
#   ping检测
#   -> telnet登录
#   -> 可选进入特权模式
#   -> 执行命令清单
#   -> 检测停止条件
#   -> 复位/重启
#   -> 清理异常会话
#   -> 等待设备恢复
#   -> 进入下一轮
#
# 停止条件:
#   如果任意命令的输出中包含独立一行 true，
#   则立即停止整个脚本，不再执行后续命令和复位操作。
#
# 使用:
#   chmod +x device_loop.exp
#   ./device_loop.exp
# ============================================================

set timeout 20
log_user 1

# ============================================================
# 【 CONFIG 配置区 —— 只需要修改这里 】
# ============================================================

# ---- 设备连接参数 ----
set ipaddress  "10.5.29.189"      ;# 设备IP
set port       23                 ;# telnet端口
set username   "adm"              ;# 登录用户名
set password   "123456"           ;# 登录密码
set enpasswd   "64391099@inhand"    ;# 特权模式密码

# ---- 模式开关 ----
set need_enable   1
# 1 = 登录后进入特权模式执行命令
# 0 = 保持普通用户模式执行命令

set reset_by_cmd  0
# 0 = 模式A: 命令执行完成后，由脚本发送 reboot
# 1 = 模式B: 命令清单中的特殊命令直接触发系统复位
#            连接中断视为预期现象，不再额外发送 reboot

# ---- 循环控制 ----
set cycles      1000                 ;# 循环次数
set interval    3                 ;# 复位前等待秒数
set last_reboot 0
# 仅模式A有效:
#   0 = 最后一轮不发送 reboot
#   1 = 最后一轮也发送 reboot
#
# 模式B是否复位由命令清单决定，此参数不适用

# ---- 失败重试 ----
set retry_gap   3                 ;# 重试间隔，单位秒
set max_retry   0
# 0 = 无限重试
# N = 重试超过N次后终止脚本

# ---- 复位恢复等待，单位秒 ----
set down_wait   30                ;# 等待设备ping掉线
set up_wait     300               ;# 等待设备ping恢复
set boot_wait   10                ;# ping恢复后等待telnet服务就绪

# ---- 文件路径 ----
set cmdfile       "commands.txt"
set cmdfile_user  "commands_user.txt"
# 检测到故障(true)时自动执行的现场采集命令清单
set capturefile   "capture_commands.txt"
set logfile       "device_${ipaddress}.log"

# ============================================================
# 【 功能模块 —— 一般不需要修改 】
# ============================================================

# ---------- 模块1: ping检测 ----------
proc ping_check {ip} {
    if {[catch {exec ping -c 2 -W 1 $ip} result]} {
        return 0
    }

    if {[regexp {100% packet loss} $result]} {
        return 0
    }

    return 1
}

# ---------- 模块2: 等待设备ping恢复 ----------
proc ping_wait_up {ip waittime} {
    set deadline [expr {[clock seconds] + $waittime}]

    while {[clock seconds] < $deadline} {
        if {[ping_check $ip]} {
            return 1
        }

        sleep 2
    }

    return 0
}

# ---------- 模块3: 等待设备ping掉线 ----------
proc ping_wait_down {ip waittime} {
    set deadline [expr {[clock seconds] + $waittime}]

    while {[clock seconds] < $deadline} {
        if {![ping_check $ip]} {
            return 1
        }

        sleep 1
    }

    return 0
}

# ---------- 模块4: 登录 ----------
# 不识别login/password等文字，只匹配末尾冒号:
#   第一次冒号 -> 发送用户名
#   第二次冒号 -> 发送密码
#   第三次冒号 -> 判定认证失败
proc do_login {ip port user passwd} {
    puts ">>> 正在登录 $ip:$port ..."

    spawn telnet $ip $port
    set ::spawn_id $spawn_id

    set sent_user 0
    set sent_pw   0

    expect {
        # 匹配冒号结尾的提示，冒号后允许有空格或换行
        -re {:\s*$} {
            if {!$sent_user} {
                set sent_user 1
                puts ">>> 收到用户名提示，发送用户名"
                send "$user\r"
                exp_continue
            }

            if {!$sent_pw} {
                set sent_pw 1
                puts ">>> 收到密码提示，发送密码"
                send "$passwd\r"
                exp_continue
            }

            puts ">>> 用户名和密码均已发送，但仍要求输入，可能认证失败"
            catch {close}
            return 0
        }

        # 出现普通用户或特权用户提示符，登录成功
        -re {[>#]\s*$} {
            return 1
        }

        timeout {
            puts ">>> 登录超时"
            catch {close}
            return 0
        }

        eof {
            puts ">>> 登录过程中连接被对端关闭"
            catch {close}
            return 0
        }
    }
}

# ---------- 模块5: 进入特权模式 ----------
proc enter_enable {enpasswd} {
    puts ">>> 尝试进入特权模式"
    send "inhand\r"

    expect {
        # 特权密码提示同样只匹配冒号
        -re {:\s*$} {
            puts ">>> 收到特权密码提示，发送特权密码"
            send "$enpasswd\r"

            expect {
                -re {[>#]\s*$} {
                    return 1
                }

                timeout {
                    puts ">>> 输入特权密码后等待提示符超时"
                    return 0
                }

                eof {
                    puts ">>> 输入特权密码后连接中断"
                    return 0
                }
            }
        }

        # 已经是特权模式
        -re {#\s*$} {
            return 1
        }

        # 仍然是普通用户模式，再尝试一次
        -re {>\s*$} {
            send "inhand\r"

            expect {
                -re {:\s*$} {
                    send "$enpasswd\r"
                    exp_continue
                }

                -re {[>#]\s*$} {
                    return 1
                }

                timeout {
                    return 0
                }

                eof {
                    return 0
                }
            }
        }

        timeout {
            puts ">>> 进入特权模式超时"
            return 0
        }

        eof {
            puts ">>> 进入特权模式时连接中断"
            return 0
        }
    }
}

# ---------- 模块6: 执行命令清单 ----------
# 返回值:
#    1 = 所有命令执行完成
#    0 = 命令文件不存在
#    2 = 检测到独立行true，需要停止整个脚本
#   -1 = 执行过程中连接中断或检测到系统复位
proc exec_commands {cmdfile logfile} {
    if {![file exists $cmdfile]} {
        puts ">>> 命令文件 $cmdfile 不存在，跳过命令执行"
        return 0
    }

    set fp [open $cmdfile r]
    set cmds [split [read $fp] "\n"]
    close $fp

    set lfp [open $logfile a]

    foreach cmd $cmds {
        set cmd [string trim $cmd]

        # 跳过空行和注释
        if {$cmd eq "" || [string match "#*" $cmd]} {
            continue
        }

        puts ">>> 执行: $cmd"
        send "$cmd\r"

        expect {
            # 自动处理确认提示
            -re {([Cc]onfirm|[Yy]es/[Nn]o|[Aa]re [Yy]ou [Ss]ure)} {
                send "y\r"
                exp_continue
            }

            # 命令执行完成，返回命令提示符
            -re {[>#]\s*$} {
                set output $expect_out(buffer)

                puts $lfp "===== $cmd ====="
                puts $lfp $output

                # 按行检查输出。
                # 只接受独立一行true，避免命令回显中的echo true造成误判。
                foreach line [split $output "\n"] {
                    set line [string trim $line]

                    if {$line eq "true"} {
                        puts ">>> 检测到设备返回true，准备停止脚本"
                        puts $lfp "STOP CONDITION TRUE: $cmd"
                        close $lfp
                        return 2
                    }
                }
            }

            timeout {
                # 软复位时，telnet可能处于半开状态:
                # 没有eof，也没有命令提示符。
                # 如果此时设备已经ping不通，判定系统已复位。
                if {$::reset_by_cmd && ![ping_check $::ipaddress]} {
                    puts ">>> 命令无响应且设备已掉线，判定系统已复位"
                    puts $lfp "RESET DETECTED: $cmd"
                    close $lfp
                    return -1
                }

                puts ">>> 命令超时: $cmd"
                puts $lfp "TIMEOUT: $cmd"
            }

            eof {
                puts ">>> 连接中断"
                puts $lfp "CONNECTION CLOSED: $cmd"
                close $lfp
                return -1
            }
        }
    }

    close $lfp
    return 1
}

# ---------- 模块7: 发送reboot ----------
proc do_reboot {} {
    puts ">>> 发送重启命令"
    send "reboot\r"

    # 这里只负责发送命令，不等待重启完成。
    # 重启状态由后续ping掉线/上线检测确认。
    expect {
        -re {([Cc]onfirm|[Yy]es/[Nn]o|[Aa]re [Yy]ou [Ss]ure)} {
            send "y\r"
        }

        -re {[>#]\s*$} {
            # 设备直接接受命令
        }

        timeout {
            # 设备没有响应也继续，最多等待全局timeout秒
        }

        eof {
            # 设备立即断开连接，属于正常现象
        }
    }
}

# ---------- 模块8: 关闭当前会话 ----------
proc close_session {} {
    catch {close}
    catch {wait}
}

# ---------- 模块9: 清理残留telnet进程 ----------
proc kill_leftover {ip port} {
    set killed 0

    catch {
        set out [exec sh -c \
            "ps -eo pid,args | grep 'telnet $ip $port' | grep -v grep"]

        foreach line [split $out "\n"] {
            set line [string trim $line]

            if {$line eq ""} {
                continue
            }

            set telnet_pid [lindex $line 0]

            if {[string is integer $telnet_pid] && $telnet_pid != [pid]} {
                catch {exec kill -9 $telnet_pid}
                puts ">>> 清理残留telnet进程 pid=$telnet_pid"
                incr killed
            }
        }
    }

    if {$killed == 0} {
        puts ">>> 无残留telnet进程"
    }
}

# ============================================================
# 【 主流程 】
# ============================================================

for {set i 1} {$i <= $cycles} {incr i} {
    puts "\n========================================"
    puts ">>> 第 $i / $cycles 轮开始  [clock format [clock seconds] -format %Y-%m-%d\ %H:%M:%S]"
    puts "========================================"

    # ---------- ① ping检测，失败自动重试 ----------
    set retry_cnt 0

    while {![ping_check $ipaddress]} {
        incr retry_cnt

        if {$max_retry > 0 && $retry_cnt > $max_retry} {
            puts ">>> ping重试超过 $max_retry 次，终止脚本"
            exit 1
        }

        puts ">>> 设备不可达，${retry_gap}秒后第 ${retry_cnt} 次重试"
        sleep $retry_gap
    }

    puts ">>> 设备可达"

    # ---------- ①.5 登录前清理残留telnet进程 ----------
    kill_leftover $ipaddress $port

    # ---------- ② 登录及可选提权，失败自动重试 ----------
    set retry_cnt 0

    while {1} {
        set ok [do_login $ipaddress $port $username $password]

        if {$ok && $need_enable} {
            set ok [enter_enable $enpasswd]
        }

        if {$ok} {
            break
        }

        close_session
        incr retry_cnt

        if {$max_retry > 0 && $retry_cnt > $max_retry} {
            puts ">>> 登录重试超过 $max_retry 次，终止脚本"
            exit 1
        }

        puts ">>> ${retry_gap}秒后第 ${retry_cnt} 次重试登录"
        sleep $retry_gap
    }

    if {$need_enable} {
        puts ">>> 登录并进入特权模式成功"
    } else {
        puts ">>> 登录成功，保持普通用户模式"
    }

    # ---------- ③ 选择命令文件 ----------
    if {$need_enable} {
        set cur_cmdfile $cmdfile
    } else {
        set cur_cmdfile $cmdfile_user
    }

    if {$reset_by_cmd && $interval > 0} {
        puts ">>> 等待 $interval 秒让系统稳定"
        sleep $interval
    }

    # ---------- ④ 执行命令 ----------
    set rc [exec_commands $cur_cmdfile $logfile]

    # 检测到独立行true:
    # 停止整个脚本，不执行剩余命令，不执行重启
    if {$rc == 2} {
        puts ">>> 停止条件成立(故障已复现)，开始采集现场信息"
        send "echo ##### FAULT CAPTURE begin, cycle $i #####\r"
        expect { -re {[>#]\s*$} {} timeout {} eof {} }
        exec_commands $capturefile $logfile
        send "echo ##### FAULT CAPTURE end #####\r"
        expect { -re {[>#]\s*$} {} timeout {} eof {} }
        puts ">>> 采集完成，清理会话并退出脚本"
        close_session
        kill_leftover $ipaddress $port
        puts ">>> 脚本已停止，日志: $logfile"
        exit 0
    }

    # 命令执行过程中连接中断
    if {$rc == -1} {
        if {$reset_by_cmd} {
            puts ">>> 连接中断，属于软复位预期现象，进入恢复等待"
        } else {
            puts ">>> 第 $i 轮命令执行中连接异常中断，终止脚本"
            close_session
            kill_leftover $ipaddress $port
            exit 1
        }
    }

    # ---------- ⑤ 复位 ----------
    # 模式A的最后一轮可以选择不发送reboot。
    #
    # 模式B的复位已经由命令清单触发，不能在这里跳过；
    # 即使是最后一轮，也需要完成恢复验证。
    if {!$reset_by_cmd && $i == $cycles && !$last_reboot} {
        puts ">>> 最后一轮，跳过复位"
        break
    }

    if {!$reset_by_cmd} {
        if {$interval > 0} {
            puts ">>> 等待 $interval 秒后重启"
            sleep $interval
        }

        do_reboot

    } else {
        if {$rc != -1} {
            puts ">>> 警告: 命令执行完毕但连接未断开，系统可能未复位"
        }
    }

    # ---------- ⑥ 强制清理异常会话 ----------
    sleep 3
    close_session
    kill_leftover $ipaddress $port

    # ---------- ⑦ 等待设备下线 ----------
    puts ">>> 等待设备下线"

    if {[ping_wait_down $ipaddress $down_wait]} {
        puts ">>> 设备已下线，确认复位生效"
    } else {
        puts ">>> 警告: $down_wait 秒内设备未下线，复位可能未生效"

        if {$reset_by_cmd} {
            puts ">>> 软复位模式下请检查复位命令是否正确"
        }
    }

    # ---------- ⑧ 等待设备上线 ----------
    puts ">>> 等待设备上线，最长 $up_wait 秒"

    if {![ping_wait_up $ipaddress $up_wait]} {
        puts ">>> 设备在 $up_wait 秒内未恢复，终止脚本"
        exit 1
    }

    puts ">>> 设备已上线，等待 $boot_wait 秒让telnet服务就绪"
    sleep $boot_wait
}

puts "\n>>> 全部 $cycles 轮循环完成，日志: $logfile"
exit 0
