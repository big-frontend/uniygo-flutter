import 'package:applog/console.dart' as console;

import 'package:service_loader/service_loader.dart';
import 'package:resource_data/ygo_data.dart';
import 'src/banlist_service.dart';

@OnServiceRegister()
void onServiceRegister() {
  console.log('ygo_banlist_mycard.dart onServiceRegister');
}

@Service(IBanlistService)
IBanlistService createMyCardBanListService() => BanlistService();
