# Rane Seventy 四轨小屏

A four-deck display and custom djay Pro mapping for the Rane Seventy mixer.

原厂 Software FX 页用两栏显示效果器名称。RC6 把这块 128 × 64 的屏幕分给四轨，从左到右是 **3、1、2、4**。打掉一路 Stem，对应的小灯就灭；开启 SYNC，轨号就反白。顺着一栏还可以看时间码、变速率、BPM、三个 FX 槽的状态、调名和移调数。

![原厂 Software FX 与 RC6 四轨页面实拍](docs/before-after.png)

## 用自己的原厂文件生成 RC6

本项目是个人改装，实测组合为 Rane Seventy、Apple 芯片 Mac 和中文版 djay Pro。先备份自己的 MIDI 映射，保留原厂更新器。

1. 下载并解压本项目。在 Finder 里对原厂更新器选择「显示包内容」，将 `Contents/Resources/ProductionApp.rbin` 复制到项目目录，命名为 `stock.rbin`。
2. 在终端进入项目目录，运行下面的命令。脚本会核对原厂文件，生成并校验 RC6，整个过程在 Mac 上完成。

   ```sh
   sh firmware/apply.sh stock.rbin ProductionApp.rbin
   ```

3. 复制一份更新器，将新生成的文件放入**副本**。接下来的更新器准备、真机写入和显示发送端配置见[带实拍的完整安装教程](https://xyahi.com/seventy/#install)。

## 让 djay 和四轨屏联动

为实体 Seventy 导入 `Rane_70_4D_STEMS.djayMidiMapping`。另两份映射分别给 OLEDLabLive 和 Tonal 虚拟端口。按安装教程启动两个发送进程后，播放曲目核对时间码，按 Stem 垫核对灯，再升一个半音核对调名与移调数。[查看按键和垫子的对照说明](https://xyahi.com/seventy/)

## RC6 文件校验

| 文件 | SHA-256 |
| --- | --- |
| 支持的原厂主程序 | `a963eb699fdcbd2a31c070b6cd4d42818ca142b9da4712b619e9b9ad75095c37` |
| 脚本生成的 RC6 | `b867d31d38c8407bb382f5eb22673bff48eace86d147878a76375cd88ed4435d` |
