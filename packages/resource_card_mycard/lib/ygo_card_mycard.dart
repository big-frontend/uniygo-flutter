import 'package:applog/console.dart' as console;
import 'package:resource_data/env_config.dart';

import 'package:service_loader/service_loader.dart';
import 'package:resource_card_mycard/src/card_service.dart';
export 'package:resource_card_mycard/src/db/card_database.dart'
    show preDownloadDatabase;

@Service(MyCardCardService)
class MyCardCardService extends CardService {
  MyCardCardService() : super(config: EnvConfig.production);
}

@OnServiceRegister()
void onServiceRegister() {
  console.log('ygo_card_mycard.dart onServiceRegister');
}
