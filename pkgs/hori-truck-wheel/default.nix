{ lib, stdenv, kernel, kernelModuleMakeFlags }:

stdenv.mkDerivation {
  pname = "hori-truck-wheel";
  version = "0.1";

  src = ./.;

  hardeningDisable = [ "pic" "format" ];
  nativeBuildInputs = kernel.moduleBuildDependencies;

  makeFlags = kernelModuleMakeFlags ++ [
    "-C"
    "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build"
    "M=$(PWD)"
    "INSTALL_MOD_PATH=${placeholder "out"}"
    "INSTALL_MOD_DIR=misc"
    "DEPMOD=true"
  ];

  buildFlags = [ "modules" ];

  # 26.11 から aggregateModules が外部モジュールごとの <名>.ko.cer を結合して
  # modules.cer を作る。kbuild の modules_install はモジュールに署名して .cer も
  # 書き出すので、手で install せずこちらを使う。
  installTargets = [ "modules_install" ];

  meta = with lib; {
    description = "HID report_fixup で HORI Truck Control System ホイールの重複 Slider を分離しブレーキ軸を有効化する";
    license = licenses.gpl2Only;
    platforms = platforms.linux;
  };
}
